import type { ChannelPresentation, ChannelItem, InboxInfo } from "./types.js";
// The store owns all visitor-side state and is the only place that talks to the
// API and the socket. The UI is a pure function of the snapshot it reads, which
// keeps re-renders cheap and makes the send path (optimistic message, then
// reconciliation by clientMessageId) explicit.

import { ApiError, VisitorApi } from './api.js';
import { windowTitle, type ResolvedOptions } from './config.js';
import { getActiveWidgetLang, widgetStrings } from './i18n.js';
import { PageviewTracker, type PageviewSnapshot } from './pageview.js';
import { VisitorSocket, type SocketStatus } from './socket.js';
import { acquireTurnstileToken, preloadTurnstile } from './turnstile.js';
import {
  toChatMessage,
  type ChatMessage,
  type Conversation,
  type Message,
  type QuotedMessage,
  type RealtimeEvent,
  type SearchHit,
  type TicketSummary,
} from './types.js';

const MAX_CACHED_MESSAGES = 300;
const TYPING_TTL_MS = 4_000;
const TYPING_THROTTLE_MS = 600;
const PAGE_SIZE = 50;

/** Form values submitted by a visitor through the offline leave-a-message card. */
export interface OfflineTicketFormInput {
  /** Visitor display name. */
  contactName: string;
  /** Visitor contact email address or phone number. */
  contact: string;
  /** Short subject line summarizing the request. */
  subject: string;
  /** Detailed description of the visitor's question. */
  description: string;
}

/** UI state for the offline leave-a-message / ticket submission card. */
export interface OfflineTicketState {
  /** Whether the offline ticket card is currently visible. */
  open: boolean;
  /** Whether a ticket creation request is currently in progress. */
  submitting: boolean;
  /** Validation or server error message for the current submission attempt. */
  error?: string;
  /** Confirmation summary returned after a successful ticket submission. */
  submitted?: TicketSummary;
}

export interface Snapshot {
 automation?: ChannelPresentation;
  status: 'IDLE' | 'BOOTSTRAPPING' | 'READY' | 'FAILED';
  error?: string;
  open: boolean;
  unread: number;
  conversations: Conversation[];
  activeId?: string;
  messages: ChatMessage[];
  hasMore: boolean;
  agentTyping: boolean;
  agentsOnline: number;
  aiEnabled: boolean;
  /** Indicates whether live chat is currently accepted under inbox operating hours. */
  acceptingLiveChat: boolean;
  /** State of the offline leave-a-message / ticket submission card. */
  offlineTicket: OfflineTicketState;
  /** 入口仍下发的再次咨询宽限期（分钟）。已结束后再发言会另开一轮，不再按它决定。 */
  reopenGraceMinutes?: number;
  connection: SocketStatus;
  uploading: number;
  offline: boolean;
  welcomeMessage: string;
  offlineMessage: string;
  rated?: number;
  /** The message being quoted, set while the visitor composes a reply to it. */
  replyTo?: QuotedMessage;
  /** Highest sequence in the open thread at the moment it was last read. */
  readBoundary: number;
  /** 当前会话里坐席已读 / 已送达的最大序号，驱动访客气泡回执。 */
  agentLastReadSequence: number;
  agentLastDeliveredSequence: number;
  /** 正在拉取当前会话历史；为 true 时 UI 不展示欢迎语，避免刷新闪一下。 */
  loadingThread: boolean;
  loadingOlder: boolean;
  search: {
    query: string;
    running: boolean;
    hits: SearchHit[];
    error?: string;
  };
}

interface StoredSession {
  visitorId: string;
  token: string;
  expiresAt: number;
  conversations: Conversation[];
}

type Listener = (snapshot: Snapshot) => void;

function localId(): string {
  return 'local-' + Date.now().toString(36) + '-' + Math.random().toString(36).slice(2, 8);
}

/**
 * Merges a reaction update into a thread. The server publishes one event per
 * toggle carrying the full aggregate for that message, so an event replaces the
 * reactions of the message it names and leaves the rest alone. Matching on the
 * message id rather than on the event's position matters when a reaction lands
 * out of order, which the socket does not promise.
 */
function mergeReactions(messages: ChatMessage[], messageId: string, reactions: ChatMessage['reactions']): ChatMessage[] {
  return messages.map((message) => (message.id === messageId ? { ...message, reactions } : message));
}

function mergeMessages(existing: ChatMessage[], incoming: ChatMessage[]): ChatMessage[] {
  const byId = new Map<string, ChatMessage>();
  // The optimistic row a send created is keyed by its local id, and the server
  // echoes that id back as clientMessageId. Indexing on both is what stops a
  // sent message from appearing twice: once greyed out and once delivered.
  const byClientId = new Map<string, ChatMessage>();
  for (const message of existing) {
    byId.set(message.id, message);
    byClientId.set(message.clientMessageId ?? message.localId, message);
  }
  for (const message of incoming) {
    const twin = byClientId.get(message.clientMessageId ?? message.localId);
    if (twin && twin.id !== message.id) {
      byId.delete(twin.id);
    }
    byId.set(message.id, message);
  }
  const merged = Array.from(byId.values());
  merged.sort((a, b) => {
    if (a.sequence !== b.sequence) {
      // Optimistic messages have no sequence yet; keep them at the end.
      if (a.sequence === 0) {
        return 1;
      }
      if (b.sequence === 0) {
        return -1;
      }
      return a.sequence - b.sequence;
    }
    return a.createdAt.localeCompare(b.createdAt);
  });
  return merged.slice(-MAX_CACHED_MESSAGES);
}

export class ChatStore {
  readonly #options: ResolvedOptions;
  readonly #api: VisitorApi;
  readonly #socket: VisitorSocket;
  readonly #listeners = new Set<Listener>();
  #state: Snapshot;
  // 原始文件仅保留在当前页面内，用于上传失败重试，不写入本地持久化存储。
  readonly #pendingFiles = new Map<string, File>();
  /** Called once when server-side white-label branding arrives from bootstrap. */
  onWhiteLabel?: (config: Partial<ResolvedOptions>) => void;
  #attachmentConversation?: Promise<void>;
  #typingTimer?: ReturnType<typeof setTimeout>;
  #typingThrottleTimer?: ReturnType<typeof setTimeout>;
  #typingSentAt = 0;
  #typingActive = false;
  #pendingTypingDraft?: string;
  #pollTimer?: ReturnType<typeof setInterval>;
  #deliveredSequence = 0;
  #receivedEvents = new Set<string>();
  #readAcknowledged = new Map<string, number>();
  #deliveredTimer?: ReturnType<typeof setTimeout>;
  #visitorId = '';
  #inboxId = '';
  #offlineTicketDismissed = false;
  readonly #pageviewTracker: PageviewTracker;

  constructor(options: ResolvedOptions) {
    this.#options = options;
    this.#api = new VisitorApi(options.endpoint);
    this.#state = {
      status: 'IDLE',
      open: false,
      unread: 0,
      conversations: [],
      messages: [],
      hasMore: false,
      agentTyping: false,
      agentsOnline: 0,
      aiEnabled: false,
      acceptingLiveChat: true,
      offlineTicket: { open: false, submitting: false },
      connection: 'CLOSED',
      uploading: 0,
      offline: false,
      welcomeMessage: options.welcomeMessage,
      offlineMessage: options.offlineMessage,
      readBoundary: 0,
      agentLastReadSequence: 0,
      agentLastDeliveredSequence: 0,
      loadingThread: false,
      loadingOlder: false,
      search: { query: '', running: false, hits: [] },
    };
    this.#socket = new VisitorSocket(options.endpoint, {
      getToken: () => this.#api.token,
      onEvent: (event) => this.#handleEvent(event),
      onStatus: (status) => this.#patch({ connection: status }),
      onReconnect: () => {
        this.#resubscribe();
        void this.#resync();
      },
    });
    this.#pageviewTracker = new PageviewTracker({
      onPageview: (pageview) => this.#reportPageview(pageview),
    });
  }

  get snapshot(): Snapshot {
    return this.#state;
  }

  get options(): ResolvedOptions {
    return this.#options;
  }

  /** Absolute, token-carrying URL for a stored attachment. */
  fileUrl(url: string): string {
    return this.#api.fileUrl(url);
  }

  subscribe(listener: Listener): () => void {
    this.#listeners.add(listener);
    listener(this.#state);
    return () => this.#listeners.delete(listener);
  }

  async init(): Promise<void> {
    if (this.#state.status === 'BOOTSTRAPPING' || this.#state.status === 'READY') {
      return;
    }
    this.#patch({ status: 'BOOTSTRAPPING', error: undefined });
    // 登录身份切换时重新验证票据，不能沿用匿名或上一个用户的缓存身份。
    const cached = (this.#options.identityToken || this.#options.bridge?.getVisitor?.()?.identityToken) ? undefined : this.#readSession();
    try {
      if (cached) {
        this.#api.setToken(cached.token);
        if (cached.conversations.length) {
          this.#patch({ conversations: cached.conversations });
        }
        // Verify the token before trusting it; an expired one answers 401 and
        // falls through to a fresh bootstrap.
        try {
          const live = await this.#api.listConversations();
          if (live.inbox) this.#applyServerWhiteLabel(live.inbox);
          this.#visitorId = cached.visitorId;
          this.#inboxId = live.inbox?.id || this.#inboxId || this.#options.inboxKey;
          const acceptingLiveChat = live.acceptingLiveChat !== false && live.inbox?.acceptingLiveChat !== false;
          const activeId = this.#pickActive(live.items ?? []);
          const conversations = live.items ?? [];
          const shouldAutoOpenTicket = !acceptingLiveChat && !this.#offlineTicketDismissed && !this.#state.offlineTicket.open;
          this.#patch({
            status: 'READY',
            agentsOnline: live.agentsOnline ?? 0,
            aiEnabled: live.aiEnabled ?? false,
            acceptingLiveChat,
            offlineTicket: shouldAutoOpenTicket
              ? { ...this.#state.offlineTicket, open: true }
              : this.#state.offlineTicket,
            reopenGraceMinutes: live.inbox?.reopenGraceMinutes,
            automation: live.automation,
            welcomeMessage: live.welcomeMessage || this.#options.welcomeMessage,
            offlineMessage: live.offlineMessage || this.#options.offlineMessage,
            conversations,
            activeId,
            rated: this.#ratingScore(conversations.find((item) => item.id === activeId)),
            // 刷新恢复会话时立刻进入加载态，首帧就不画欢迎语。
            loadingThread: Boolean(activeId),
          });
          this.#afterReady();
          return;
        } catch (error) {
          if (!(error instanceof ApiError) || !error.isAuthError) {
            throw error;
          }
        }
      }
      await this.#bootstrap();
    } catch (error) {
      this.#patch({ status: 'FAILED', error: error instanceof Error ? error.message : widgetStrings(getActiveWidgetLang()).initFailed });
      this.#emit({ type: 'error', data: this.#state.error });
    }
  }

  async #bootstrap(): Promise<void> {
    const bridge = this.#options.bridge?.getVisitor?.();
    const result = await this.#api.bootstrap({
      inboxKey: this.#options.inboxKey,
      identityToken: bridge?.identityToken ?? this.#options.identityToken,
      externalId: bridge?.externalId ?? this.#options.externalId,
      displayName: bridge?.displayName ?? this.#options.displayName,
      email: bridge?.email ?? this.#options.email,
      phone: bridge?.phone ?? this.#options.phone,
      locale: this.#options.locale ?? (typeof navigator !== 'undefined' ? navigator.language : undefined),
      attributes: this.#options.attributes,
      referrer: this.#options.referrer ?? (typeof document !== 'undefined' ? document.referrer : undefined),
    });
    this.#api.setToken(result.token);
    this.#visitorId = result.visitorId;
    this.#inboxId = result.inbox?.id || this.#options.inboxKey;
    this.#writeSession({
      visitorId: result.visitorId,
      token: result.token,
      expiresAt: Date.now() + Math.max(result.expiresIn - 60, 60) * 1000,
      conversations: this.#state.conversations,
    });
    const conversations = await this.#api.listConversations().then((page) => page.items ?? []).catch(() => []);
    const activeId = this.#pickActive(conversations);
    const acceptingLiveChat = result.acceptingLiveChat !== false && result.inbox?.acceptingLiveChat !== false;
    const shouldAutoOpenTicket = !acceptingLiveChat && !this.#offlineTicketDismissed && !this.#state.offlineTicket.open;
    this.#patch({
      status: 'READY',
      agentsOnline: result.agentsOnline,
      aiEnabled: result.aiEnabled,
      acceptingLiveChat,
      offlineTicket: shouldAutoOpenTicket
        ? { ...this.#state.offlineTicket, open: true }
        : this.#state.offlineTicket,
      reopenGraceMinutes: result.inbox.reopenGraceMinutes,
      automation: result.inbox.automation,
      welcomeMessage: result.inbox.welcomeMessage || this.#options.welcomeMessage,
      offlineMessage: result.inbox.offlineMessage || this.#options.offlineMessage,
      conversations,
      activeId,
      rated: this.#ratingScore(conversations.find((item) => item.id === activeId)),
      loadingThread: Boolean(activeId),
    });
    this.#applyServerWhiteLabel(result.inbox);
    this.#afterReady();
  }

  #onVisible = (): void => { if (this.#state.open && document.visibilityState === 'visible') { void this.#resync(); } };

  #afterReady(): void {
    if (typeof document !== 'undefined') document.addEventListener('visibilitychange', this.#onVisible);
    if (typeof window !== 'undefined') window.addEventListener('focus', this.#onVisible);
    this.#socket.connect();
    this.#pageviewTracker.start();
    if (this.#state.activeId) {
      this.#socket.subscribe(this.#state.activeId);
      void this.#loadMessages(this.#state.activeId);
    }
    this.#emit({ type: 'ready', data: { visitorReady: true } });
    // A slow safety net: notifications are pushed, but a proxy that silently
    // drops an idle socket still resolves within one interval.
    this.#pollTimer = setInterval(() => {
      if (this.#state.open && (this.#state.connection !== 'OPEN' || document.visibilityState === 'visible')) {
        void this.#resync();
      }
    }, 20_000);
  }

  /** Overlays server-provided white-label branding onto the options and notifies the view. */
  #applyServerWhiteLabel(inbox: InboxInfo): void {
    const wl: Partial<ResolvedOptions> = {};
    if (inbox.logoUrl) wl.logoUrl = inbox.logoUrl;
    if (inbox.avatarUrl) wl.avatarUrl = inbox.avatarUrl;
    if (inbox.fontFamily) wl.fontFamily = inbox.fontFamily;
    if (typeof inbox.bubbleRadius === 'number') wl.bubbleRadius = inbox.bubbleRadius;
    if ('customCss' in inbox) wl.customCss = inbox.customCss || '';
    if (typeof inbox.hidePoweredBy === 'boolean') wl.hidePoweredBy = inbox.hidePoweredBy;
    if (inbox.poweredByUrl) wl.poweredByUrl = inbox.poweredByUrl;
    if ('turnstileSiteKey' in inbox) wl.turnstileSiteKey = inbox.turnstileSiteKey || '';
    if (Object.keys(wl).length === 0) {
      return;
    }
    if (this.#state.open && wl.turnstileSiteKey) {
      preloadTurnstile(wl.turnstileSiteKey);
    }
    if (Object.entries(wl).every(([key,value]) => this.#options[key as keyof ResolvedOptions] === value)) return;
    Object.assign(this.#options, wl);
    this.onWhiteLabel?.(wl);
  }

  destroy(): void {
    if (typeof document !== 'undefined') document.removeEventListener('visibilitychange', this.#onVisible);
    if (typeof window !== 'undefined') window.removeEventListener('focus', this.#onVisible);
    this.#pageviewTracker.stop();
    this.#pendingFiles.clear();
    this.#socket.close();
    if (this.#pollTimer) {
      clearInterval(this.#pollTimer);
      this.#pollTimer = undefined;
    }
    if (this.#typingTimer) {
      clearTimeout(this.#typingTimer);
      this.#typingTimer = undefined;
    }
    if (this.#typingThrottleTimer) {
      clearTimeout(this.#typingThrottleTimer);
      this.#typingThrottleTimer = undefined;
    }
    this.#pendingTypingDraft = undefined;
    this.#typingActive = false;
    if (this.#deliveredTimer) {
      clearTimeout(this.#deliveredTimer);
      this.#deliveredTimer = undefined;
    }
    this.#listeners.clear();
  }

  open(): void {
    this.#patch({ open: true });
    this.#emit({ type: 'open' });
    if (this.#options.turnstileSiteKey) {
      preloadTurnstile(this.#options.turnstileSiteKey);
    }
    if (this.#state.status === 'IDLE') {
      void this.init();
      return;
    }
    if (this.#state.activeId) {
      void this.#markRead();
    }
  }

  close(): void {
    this.#patch({ open: false });
    this.#emit({ type: 'close' });
  }

  toggle(): void {
    if (this.#state.open) {
      this.close();
    } else {
      this.open();
    }
  }

  async selectConversation(id: string): Promise<void> {
    const target = this.#state.conversations.find((item) => item.id === id);
    if (!target || this.#state.activeId === id) {
      return;
    }
    await this.#switchTo(id);
  }

  /** 已结束的一轮只读查看。重新发起才另开一轮，消息不回到旧线程。 */
  async beginNewConsultation(): Promise<void> {
    this.clearActive();
    await this.startConversation('');
  }

  /** 切换当前会话线程：退订旧会话、清空线程并拉取新历史。 */
  async #switchTo(id: string, fresh?: Conversation): Promise<void> {
    const previous = this.#state.activeId;
    if (previous && previous !== id) {
      this.#stopTyping(previous);
      this.#socket.unsubscribe(previous);
    }
    const conversations = fresh
      ? [fresh, ...this.#state.conversations.filter((item) => item.id !== fresh.id)]
      : this.#state.conversations;
    const opened = fresh ?? conversations.find((item) => item.id === id);
    this.#patch({
      conversations,
      activeId: id,
      messages: [],
      hasMore: false,
      rated: this.#ratingScore(opened),
      replyTo: undefined,
      readBoundary: 0,
      agentLastReadSequence: 0,
      agentLastDeliveredSequence: 0,
      loadingThread: true,
      search: { query: '', running: false, hits: [] },
    });
    this.#writeSession({ ...this.#requireSession(), conversations });
    this.#socket.subscribe(id);
    await this.#loadMessages(id);
  }

  /** Returns to the conversation picker and drops the open thread. */
  clearActive(): void {
    const previous = this.#state.activeId;
    if (!previous) {
      return;
    }
    this.#stopTyping(previous);
    this.#socket.unsubscribe(previous);
    this.#patch({
      activeId: undefined,
      messages: [],
      hasMore: false,
      rated: undefined,
      agentTyping: false,
      replyTo: undefined,
      readBoundary: 0,
      agentLastReadSequence: 0,
      agentLastDeliveredSequence: 0,
      loadingThread: false,
      search: { query: '', running: false, hits: [] },
    });
  }

  /**
   * Quotes a message in the composer. The quote is a snapshot taken now: if the
   * original is edited or recalled later, the visitor's reply still shows what
   * they were answering.
   */
  quote(message: ChatMessage): void {
    this.#patch({
      replyTo: {
        id: message.id,
        sequence: message.sequence,
        senderType: message.senderType,
        senderName: message.senderName,
        messageType: message.messageType,
        content: message.content,
        deletedAt: message.deletedAt,
      },
    });
  }

  clearQuote(): void {
    this.#patch({ replyTo: undefined });
  }

  /** Starts a new conversation, optionally with the first message included. */
  async startConversation(content: string, subject?: string): Promise<void> {
    const optimistic: ChatMessage | undefined = content.trim()
      ? {
          id: localId(),
          localId: '',
          conversationId: '',
          senderType: 'VISITOR',
          sequence: 0,
          messageType: 'TEXT',
          content,
          attachments: [],
          createdAt: new Date().toISOString(),
          delivery: 'SENDING',
          reactions: [],
        }
      : undefined;
    if (optimistic) {
      optimistic.localId = optimistic.id;
      this.#patch({ messages: [...this.#state.messages, optimistic] });
    }
    try {
      const created = await this.#createFreshRow(content, subject);
      await this.#switchTo(created.id, created);
      this.#emit({ type: 'conversation', data: created });
    } catch (error) {
      if (optimistic) {
        this.#failMessage(optimistic.localId, error);
      }
      this.#emit({ type: 'error', data: error instanceof Error ? error.message : widgetStrings(getActiveWidgetLang()).createConversationFailed });
    }
  }

  async #createFreshRow(content: string, subject?: string): Promise<Conversation> {
    const turnstileToken = this.#options.turnstileSiteKey
      ? await acquireTurnstileToken(this.#options.turnstileSiteKey, 'chat_start')
      : undefined;
    const created = await this.#api.createConversation(
      subject ?? this.#options.subject ?? '',
      content,
      this.#options.source ?? (this.#options.embedded ? 'APP' : 'WEB'),
      turnstileToken,
    );
    return created.conversation;
  }

  /**
   * Reads one page further back in history. `before` is the sequence of the
   * oldest message currently rendered, so the server returns what precedes it
   * without re-sending what is already on screen.
   */
  async loadOlder(): Promise<void> {
    const id = this.#state.activeId;
    if (!id || this.#state.loadingOlder) {
      return;
    }
    const oldest = this.#state.messages.find((message) => message.sequence > 0);
    if (!oldest) {
      return;
    }
    this.#patch({ loadingOlder: true });
    try {
      const page = await this.#api.pageMessages(id, { before: oldest.sequence, limit: PAGE_SIZE });
      const older = (page.items ?? []).map(toChatMessage);
      this.#patch({
        messages: mergeMessages([...older, ...this.#state.messages], []),
        hasMore: page.hasOlder,
      });
    } catch {
      // A failed page leaves the scroll position alone; the visitor can retry
      // by scrolling again.
    } finally {
      this.#patch({ loadingOlder: false });
    }
  }

  /** Kept as an alias so existing call sites keep working. */
  async loadMore(): Promise<void> {
    return this.loadOlder();
  }

  /**
   * Searches the open thread. The server returns excerpts with the matched
   * terms already wrapped in << >>, so the UI highlights what the database
   * actually matched rather than re-implementing the tokenizer in the browser.
   */
  async search(query: string): Promise<void> {
    const id = this.#state.activeId;
    const trimmed = query.trim();
    if (!id) {
      return;
    }
    if (!trimmed) {
      this.#patch({ search: { query: '', running: false, hits: [] } });
      return;
    }
    this.#patch({ search: { query: trimmed, running: true, hits: this.#state.search.hits } });
    try {
      const result = await this.#api.search(id, trimmed);
      // A slow response must not overwrite a newer query's results.
      if (this.#state.search.query !== trimmed) {
        return;
      }
      this.#patch({ search: { query: trimmed, running: false, hits: result.items ?? [] } });
    } catch (error) {
      if (this.#state.search.query !== trimmed) {
        return;
      }
      this.#patch({
        search: {
          query: trimmed,
          running: false,
          hits: [],
          error: error instanceof Error ? error.message : widgetStrings(getActiveWidgetLang()).searchFailed,
        },
      });
    }
  }

  clearSearch(): void {
    this.#patch({ search: { query: '', running: false, hits: [] } });
  }

  async selectChannelItem(item: ChannelItem): Promise<void> {
    if (item.action === 'LINK') return;
    // 菜单动作由服务器重新校验，客户端不能指定任意机器人回复内容。
    await this.send(item.title, [], 'TEXT', undefined, { menuId: item.id });
  }

  async send(
    content: string,
    attachmentIds: string[] = [],
    messageType: ChatMessage['messageType'] = 'TEXT',
    replyToId?: string,
    metadata?: Record<string, unknown>,
  ): Promise<void> {
    let id = this.#state.activeId;
    const text = content.trim();
    if (!text && attachmentIds.length === 0) {
      return;
    }
    this.#stopTyping(id);
    const activeConversation = this.#state.conversations.find((item) => item.id === id);
    if (activeConversation?.status === 'RESOLVED') {
      // 已结束的一轮保持归档。先另开一轮，附件和这条消息都进新会话。
      id = undefined;
      this.#patch({ replyTo: undefined });
    }
    const quote = this.#state.replyTo;
    const optimistic: ChatMessage = {
      id: localId(),
      localId: '',
      conversationId: id ?? '',
      senderType: 'VISITOR',
      sequence: 0,
      messageType,
      content: text,
      attachments: [],
      createdAt: new Date().toISOString(),
      delivery: 'SENDING',
      replyTo: quote,
      metadata,
      reactions: [],
    };
    optimistic.localId = optimistic.id;
    this.#patch({ messages: [...this.#state.messages, optimistic], replyTo: undefined });

    if (!id) {
      // 首条文字也走带 clientMessageId 的发送接口，避免建会话首消息
      // 与乐观消息使用不同标识，造成重复气泡和永久“发送中”。
      id = await this.#ensureAttachmentConversation();
      if (!id) {
        this.#failMessage(optimistic.localId, new Error(widgetStrings(getActiveWidgetLang()).createConversationFailedRetry));
        return;
      }
      optimistic.conversationId = id;
    }
    // 切线程会清空历史；刚建会话或分流时把这条乐观气泡放回新线程，避免气泡消失。
    if (!this.#state.messages.some((message) => message.localId === optimistic.localId)) {
      this.#patch({ messages: [...this.#state.messages, optimistic] });
    }
    try {
      const saved = await this.#api.sendMessage(id, {
        content: text,
        clientMessageId: optimistic.localId,
        messageType,
        attachmentIds,
        replyToId: replyToId ?? quote?.id,
        metadata,
      });
      saved.attachments = this.#resolveAttachments(saved, optimistic);
      this.#patch({ messages: mergeMessages(this.#state.messages, [toChatMessage(saved)]) });
      this.#emit({ type: 'sent', data: saved });
      if (saved.conversationId !== id) {
        await this.#switchTo(saved.conversationId);
        void this.#refreshActiveSummary(saved.conversationId);
      } else {
        void this.#refreshActiveSummary(id);
      }
    } catch (error) {
      if (error instanceof ApiError && error.isAuthError) {
        await this.#recoverToken();
      }
      this.#failMessage(optimistic.localId, error);
      this.#emit({ type: 'failed', data: { localId: optimistic.localId, message: error instanceof Error ? error.message : widgetStrings(getActiveWidgetLang()).sendFailed } });
    }
  }

  /**
   * Sends a recorded voice note. The browser records to a Blob, the upload
   * endpoint stores it as an attachment, and the message that references it is
   * typed AUDIO so the transcript renders a player rather than a download link.
   * Duration travels in metadata because the player needs it before the audio
   * element has loaded enough to report it.
   */
  async sendVoice(blob: Blob, durationMs: number): Promise<void> {
    const id = await this.#ensureAttachmentConversation();
    if (!id) {
      this.#emit({ type: 'error', data: widgetStrings(getActiveWidgetLang()).startConversationFirst });
      return;
    }
    const voiceLabel = widgetStrings(getActiveWidgetLang()).voiceMessageLabel;
    const extension = blob.type.includes('ogg') ? 'ogg' : blob.type.includes('mp4') ? 'm4a' : 'webm';
    const file = new File([blob], `voice-${Date.now()}.${extension}`, {
      type: blob.type || 'audio/webm',
    });
    const placeholder: ChatMessage = {
      id: localId(),
      localId: '',
      conversationId: id,
      senderType: 'VISITOR',
      sequence: 0,
      messageType: 'AUDIO',
      content: voiceLabel,
      attachments: [
        {
          id: '',
          fileName: file.name,
          contentType: file.type,
          sizeBytes: file.size,
          url: URL.createObjectURL(blob),
        },
      ],
      createdAt: new Date().toISOString(),
      delivery: 'SENDING',
      reactions: [],
      metadata: { durationMs: Math.round(durationMs) },
    };
    placeholder.localId = placeholder.id;
    this.#pendingFiles.set(placeholder.localId, file);
    this.#patch({ messages: [...this.#state.messages, placeholder], uploading: this.#state.uploading + 1 });
    try {
      const uploaded = await this.#api.upload(id, file);
      placeholder.attachments = [uploaded];
      const saved = await this.#api.sendMessage(id, {
        content: voiceLabel,
        clientMessageId: placeholder.localId,
        messageType: 'AUDIO',
        attachmentIds: [uploaded.id],
        metadata: { durationMs: Math.round(durationMs) },
      });
      saved.attachments = saved.attachments?.length ? saved.attachments : [uploaded];
      this.#pendingFiles.delete(placeholder.localId);
      this.#emit({ type: 'sent', data: saved });
      if (saved.conversationId !== id) {
        await this.#switchTo(saved.conversationId);
        void this.#refreshActiveSummary(saved.conversationId);
      } else {
        this.#patch({ messages: mergeMessages(this.#state.messages, [toChatMessage(saved)]) });
        void this.#refreshActiveSummary(id);
      }
    } catch (error) {
      this.#failMessage(placeholder.localId, error);
      this.#emit({ type: 'failed', data: { localId: placeholder.localId, message: error instanceof Error ? error.message : widgetStrings(getActiveWidgetLang()).voiceSendFailed } });
    } finally {
      this.#patch({ uploading: Math.max(this.#state.uploading - 1, 0) });
    }
  }

  async sendFiles(files: FileList | File[]): Promise<void> {
    const list = Array.from(files);
    if (!list.length) {
      return;
    }
    const id = await this.#ensureAttachmentConversation();
    if (!id) {
      this.#emit({ type: 'error', data: '请先发送一条消息以开始对话' });
      return;
    }
    for (const file of list) {
      await this.#sendOneFile(id, file);
    }
  }

  async #ensureAttachmentConversation(): Promise<string | undefined> {
    const active = this.#state.conversations.find((item) => item.id === this.#state.activeId);
    if (this.#state.activeId && active?.status !== 'RESOLVED') {
      return this.#state.activeId;
    }
    // 还没有会话，或当前一轮已经结束时，另开一轮。
    this.#attachmentConversation ??= this.startConversation('').then(() => undefined);
    try {
      await this.#attachmentConversation;
      return this.#state.activeId;
    } finally {
      this.#attachmentConversation = undefined;
    }
  }

  async #sendOneFile(conversationId: string, file: File): Promise<void> {
    const placeholder: ChatMessage = {
      id: localId(),
      localId: '',
      conversationId,
      senderType: 'VISITOR',
      sequence: 0,
      messageType: file.type.startsWith('image/') ? 'IMAGE' : 'FILE',
      content: file.name,
      attachments: [
        {
          id: '',
          fileName: file.name,
          contentType: file.type || 'application/octet-stream',
          sizeBytes: file.size,
          url: file.type.startsWith('image/') ? URL.createObjectURL(file) : '',
        },
      ],
      createdAt: new Date().toISOString(),
      delivery: 'SENDING',
      reactions: [],
    };
    placeholder.localId = placeholder.id;
    this.#pendingFiles.set(placeholder.localId, file);
    this.#patch({ messages: [...this.#state.messages, placeholder], uploading: this.#state.uploading + 1 });
    try {
      const uploaded = await this.#api.upload(conversationId, file);
      placeholder.attachments = [uploaded];
      const saved = await this.#api.sendMessage(conversationId, {
        content: file.name,
        clientMessageId: placeholder.localId,
        messageType: placeholder.messageType,
        attachmentIds: [uploaded.id],
      });
      saved.attachments = saved.attachments?.length ? saved.attachments : [uploaded];
      this.#pendingFiles.delete(placeholder.localId);
      this.#emit({ type: 'sent', data: saved });
      if (saved.conversationId !== conversationId) {
        await this.#switchTo(saved.conversationId);
        void this.#refreshActiveSummary(saved.conversationId);
      } else {
        this.#patch({ messages: mergeMessages(this.#state.messages, [toChatMessage(saved)]) });
        void this.#refreshActiveSummary(conversationId);
      }
    } catch (error) {
      this.#failMessage(placeholder.localId, error);
      this.#emit({ type: 'failed', data: { localId: placeholder.localId, message: error instanceof Error ? error.message : '上传失败' } });
    } finally {
      this.#patch({ uploading: Math.max(this.#state.uploading - 1, 0) });
    }
  }

  /** Re-sends a message that failed, reusing its original local id. */
  async retry(localIdValue: string): Promise<void> {
    const target = this.#state.messages.find((message) => message.localId === localIdValue);
    if (!target) {
      return;
    }
    const attachmentIds = target.attachments.map((attachment) => attachment.id).filter(Boolean);
    this.#patch({
      messages: this.#state.messages.map((message) =>
        message.localId === localIdValue ? { ...message, delivery: 'SENDING', error: undefined } : message,
      ),
    });
    try {
      await this.#ensureAttachmentConversation();
      const id = this.#state.activeId!;
      // 还没有会话时会先建一条。切线程后原失败气泡要跟随过去，否则界面上像丢了消息。
      if (!this.#state.messages.some((message) => message.localId === localIdValue)) {
        this.#patch({ messages: [...this.#state.messages, { ...target, conversationId: id, delivery: 'SENDING', error: undefined }] });
      }
      if (target.messageType !== 'TEXT' && attachmentIds.length === 0) {
        const file = this.#pendingFiles.get(localIdValue);
        if (!file) throw new Error('原始文件已不可用，请重新选择文件');
        const uploaded = await this.#api.upload(id, file);
        target.attachments = [uploaded];
        attachmentIds.push(uploaded.id);
      }
      const saved = await this.#api.sendMessage(id, {
        content: target.content,
        clientMessageId: target.localId,
        messageType: target.messageType,
        attachmentIds,
        replyToId: target.replyTo?.id,
        metadata: target.metadata as Record<string, unknown> | undefined,
      });
      this.#pendingFiles.delete(localIdValue);
      saved.attachments = saved.attachments?.length ? saved.attachments : target.attachments;
      if (saved.conversationId !== id) {
        await this.#switchTo(saved.conversationId);
      } else {
        this.#patch({ messages: mergeMessages(this.#state.messages, [toChatMessage(saved)]) });
      }
    } catch (error) {
      this.#failMessage(localIdValue, error);
    }
  }

  async rate(score: number, comment = ''): Promise<void> {
    const id = this.#state.activeId;
    if (!id) {
      return;
    }
    try {
      await this.#api.rate(id, score, comment);
      this.#patch({
        rated: score,
        conversations: this.#state.conversations.map((item) =>
          item.id === id ? { ...item, rating: score } : item,
        ),
      });
      this.#emit({ type: 'rating', data: { score } });
    } catch (error) {
      this.#emit({ type: 'error', data: error instanceof Error ? error.message : '评价失败' });
    }
  }

  /** Asks a human agent to take over from the AI on the active conversation. */
  async requestHandoff(_messageId?: string): Promise<void> {
    const id = this.#state.activeId;
    if (!id) {
      this.#emit({ type: 'error', data: '当前没有可转接的会话' });
      return;
    }
    try {
      await this.#api.requestHandoff(id);
      this.#emit({ type: 'handoff', data: { conversationId: id } });
    } catch (error) {
      this.#emit({ type: 'error', data: error instanceof Error ? error.message : '转接人工失败' });
    }
  }

  /**
   * Reports the visitor's typing state and transient draft sneak-peek (capped at
   * 200 characters) throttled to 600ms, or immediately sends `typing: false`
   * when the input is cleared. Network errors fail silently.
   */
  notifyTyping(draft = ''): void {
    const id = this.#state.activeId;
    if (!id) {
      return;
    }
    const clipped = draft.slice(0, 200);
    if (!clipped.trim()) {
      this.#stopTyping(id);
      return;
    }
    const now = Date.now();
    const elapsed = now - this.#typingSentAt;
    if (elapsed >= TYPING_THROTTLE_MS) {
      if (this.#typingThrottleTimer) {
        clearTimeout(this.#typingThrottleTimer);
        this.#typingThrottleTimer = undefined;
      }
      this.#pendingTypingDraft = undefined;
      this.#typingSentAt = now;
      this.#typingActive = true;
      void this.#api.typing(id, { typing: true, draft: clipped }).catch(() => undefined);
      return;
    }
    this.#pendingTypingDraft = clipped;
    if (!this.#typingThrottleTimer) {
      this.#typingThrottleTimer = setTimeout(() => {
        this.#typingThrottleTimer = undefined;
        const activeId = this.#state.activeId;
        const pending = this.#pendingTypingDraft;
        this.#pendingTypingDraft = undefined;
        if (!activeId || !pending) {
          return;
        }
        this.#typingSentAt = Date.now();
        this.#typingActive = true;
        void this.#api.typing(activeId, { typing: true, draft: pending }).catch(() => undefined);
      }, TYPING_THROTTLE_MS - elapsed);
    }
  }

  /**
   * Opens the offline leave-a-message / ticket submission card and clears any
   * prior error message.
   */
  openOfflineTicket(): void {
    this.#offlineTicketDismissed = false;
    this.#patch({
      offlineTicket: {
        ...this.#state.offlineTicket,
        open: true,
        error: undefined,
      },
    });
  }

  /**
   * Closes the offline ticket card and marks it dismissed so background
   * resyncs do not re-open it unexpectedly.
   */
  closeOfflineTicket(): void {
    this.#offlineTicketDismissed = true;
    this.#patch({
      offlineTicket: {
        ...this.#state.offlineTicket,
        open: false,
        error: undefined,
      },
    });
  }

  /**
   * Resets a confirmed ticket state so the visitor can compose and submit
   * another offline inquiry.
   */
  resetOfflineTicket(): void {
    this.#patch({
      offlineTicket: {
        open: true,
        submitting: false,
        error: undefined,
        submitted: undefined,
      },
    });
  }

  /**
   * Validates and submits an offline leave-a-message ticket to
   * `POST /api/v1/widget/tickets`, updating loading, error, and confirmation
   * states in the store snapshot.
   */
  async submitOfflineTicket(input: OfflineTicketFormInput): Promise<TicketSummary | undefined> {
    const s = widgetStrings(getActiveWidgetLang());
    const contactName = input.contactName.trim();
    const contact = input.contact.trim();
    const description = input.description.trim();
    const subject = input.subject.trim() || description.slice(0, 80);
    if (!contactName || !contact || !description) {
      this.#patch({
        offlineTicket: {
          ...this.#state.offlineTicket,
          open: true,
          submitting: false,
          error: s.ticketValidationRequired,
        },
      });
      return undefined;
    }
    if (this.#state.status === 'IDLE' || this.#state.status === 'FAILED') {
      await this.init();
    }
    this.#patch({
      offlineTicket: {
        open: true,
        submitting: true,
        error: undefined,
        submitted: undefined,
      },
    });
    const isEmail = contact.includes('@');
    try {
      const turnstileToken =
        !this.#state.activeId && this.#options.turnstileSiteKey
          ? await acquireTurnstileToken(this.#options.turnstileSiteKey, 'ticket_submit')
          : undefined;
      const created = await this.#api.createTicket({
        contactName,
        contactEmail: isEmail ? contact : undefined,
        contactPhone: isEmail ? undefined : contact,
        subject,
        description,
        conversationId: this.#state.activeId,
        turnstileToken,
      });
      const summary: TicketSummary = {
        ...created,
        subject: created.subject || subject,
      };
      this.#patch({
        offlineTicket: {
          open: true,
          submitting: false,
          error: undefined,
          submitted: summary,
        },
      });
      return summary;
    } catch (error) {
      if (error instanceof ApiError && error.isAuthError) {
        await this.#recoverToken();
      }
      const message = error instanceof Error && error.message ? error.message : s.ticketSubmitFailed;
      this.#patch({
        offlineTicket: {
          open: true,
          submitting: false,
          error: message,
          submitted: undefined,
        },
      });
      return undefined;
    }
  }

  /** Cancels any pending typing throttle and notifies the backend that typing stopped. */
  #stopTyping(conversationId?: string): void {
    if (this.#typingThrottleTimer) {
      clearTimeout(this.#typingThrottleTimer);
      this.#typingThrottleTimer = undefined;
    }
    this.#pendingTypingDraft = undefined;
    if (!this.#typingActive) {
      return;
    }
    this.#typingActive = false;
    this.#typingSentAt = 0;
    const id = conversationId ?? this.#state.activeId;
    if (id) {
      void this.#api.typing(id, { typing: false, draft: '' }).catch(() => undefined);
    }
  }

  /** Sends a deduplicated pageview event to the backend, failing silently on error. */
  #reportPageview(pageview: PageviewSnapshot): void {
    if (this.#state.status !== 'READY' || !this.#visitorId) {
      return;
    }
    void this.#api
      .reportPageview({
        visitorId: this.#visitorId,
        inboxId: this.#inboxId || this.#options.inboxKey,
        url: pageview.url,
        title: pageview.title,
        referrer: pageview.referrer,
      })
      .catch(() => undefined);
  }

  /**
   * 坐席上报送达 / 已读后，推进访客气泡回执；只处理当前打开的会话。
   */
  #applyAgentReceipt(event: RealtimeEvent, read: boolean): void {
    if (event.conversationId !== this.#state.activeId) {
      return;
    }
    const data = event.data as { readerType?: string; sequence?: number } | undefined;
    if (data?.readerType !== 'AGENT') {
      return;
    }
    const sequence = Number(data.sequence) || 0;
    if (sequence <= 0) {
      return;
    }
    const patch: Partial<Snapshot> = {};
    if (sequence > this.#state.agentLastDeliveredSequence) {
      patch.agentLastDeliveredSequence = sequence;
    }
    if (read && sequence > this.#state.agentLastReadSequence) {
      patch.agentLastReadSequence = sequence;
    }
    if (Object.keys(patch).length) {
      this.#patch(patch);
    }
  }

  /**
   * 上报本机已持有的最高 sequence，让客服气泡出现「已送达」。
   * 送达 ≠ 已读：面板收起、后台标签、页面失焦时只要消息已进本地列表就应送达；
   * 只有访客真正打开并看见会话时才走 #markRead →「已读」。
   * 水位只前进；突发消息用短防抖合并成一次 REST。
   */
  #markDelivered(): void {
    const id = this.#state.activeId;
    // 故意不要求 open / visible / focus，否则已送达会被已读盖掉，三态只剩未读与已读。
    if (!id || this.#state.status !== 'READY') {
      return;
    }
    const last = this.#state.messages.filter((message) => message.sequence > 0).at(-1);
    if (!last || last.sequence <= this.#deliveredSequence) {
      return;
    }
    this.#deliveredSequence = last.sequence;
    if (this.#deliveredTimer) {
      return;
    }
    this.#deliveredTimer = setTimeout(() => {
      this.#deliveredTimer = undefined;
      const sequence = this.#deliveredSequence;
      if (sequence > 0) {
        void this.#api.markDelivered(id, sequence).catch(() => undefined);
      }
    }, 400);
  }

  /**
   * Clears the unread badge and moves the divider. The boundary is captured
   * before it is cleared so the UI can draw "以下为新消息" once and not again on
   * the next render.
   */
  async #markRead(): Promise<void> {
    const id = this.#state.activeId;
    // 已读必须面板打开且页面可见有焦点，才能与「已送达」区分开。
    // 嵌在 App / H5 iframe 里时，焦点常在外层，不能因此不上报已读。
    const inHost = this.#inHost();
    const hidden = typeof document !== 'undefined' && document.visibilityState === 'hidden';
    const blurred = !inHost && typeof document !== 'undefined' && typeof document.hasFocus === 'function' && !document.hasFocus();
    if (!id || this.#state.status !== 'READY' || !this.#state.open || hidden || blurred) {
      return;
    }
    const loaded = this.#state.messages.filter((message) => message.sequence > 0).at(-1);
    const known = this.#state.conversations.find((item) => item.id === id);
    // 首屏可能只是最早一页。打开会话要标到当前最后一条，否则后面的未读会留在列表上。
    const boundary = Math.max(loaded?.sequence ?? 0, known?.lastSequence ?? 0);
    if (boundary <= 0) return;
    try { await this.#api.markRead(id, boundary); } catch { return; }
    const acknowledged = Math.max(boundary, this.#readAcknowledged.get(id) ?? 0);
    this.#readAcknowledged.set(id, acknowledged);
    if (this.#state.activeId !== id) { void this.#resync(); return; }
    const newerUnread = this.#state.messages.filter(m => m.sequence > acknowledged && m.senderType !== 'VISITOR').length;
    const unread = this.#state.conversations.filter(item => item.id !== id).reduce((total, item) => total + (item.visitorUnread ?? 0), newerUnread);
    this.#patch({
      unread,
      readBoundary: this.#state.unread > 0 || this.#state.readBoundary === 0 ? boundary : this.#state.readBoundary,
      conversations: this.#state.conversations.map((item) => (item.id === id ? { ...item, visitorUnread: newerUnread } : item)),
    });
    this.#emit({ type: 'unread', data: { count: unread } });
  }

  async #loadMessages(id: string): Promise<void> {
    // 拉历史期间先占住 loading，避免空列表误画欢迎语。
    if (this.#state.activeId === id) {
      this.#patch({ loadingThread: true });
    }
    try {
      const page = await this.#api.pageMessages(id, { limit: PAGE_SIZE });
      if (this.#state.activeId !== id) {
        return;
      }
      const messages = (page.items ?? []).map(toChatMessage);
      // The server's unread count is what the visitor has not seen, so the
      // boundary sits that many sequences below the tail.
      const boundary =
        (page.visitorUnread ?? 0) > 0 ? Math.max((page.lastSequence ?? 0) - (page.visitorUnread ?? 0), 0) : 0;
      this.#patch({
        messages: mergeMessages(messages, this.#state.messages),
        hasMore: page.hasOlder,
        readBoundary: boundary,
        loadingThread: false,
        // 拉历史时同步坐席回执水位，避免只靠推送导致首屏全是「未读」。
        agentLastReadSequence: Math.max(page.agentLastReadSequence ?? 0, this.#state.agentLastReadSequence),
        agentLastDeliveredSequence: Math.max(
          page.agentLastDeliveredSequence ?? 0,
          this.#state.agentLastDeliveredSequence,
        ),
      });
      this.#markDelivered();
      if (this.#state.open) {
        void this.#markRead();
      }
    } catch (error) {
      if (this.#state.activeId === id) {
        this.#patch({ loadingThread: false });
      }
      if (error instanceof ApiError && error.isAuthError) {
        await this.#recoverToken();
      }
    }
  }

  /**
   * Pulls the conversation list and the active thread from REST. Runs after a
   * reconnect and on a slow timer, so a missed push can only ever be a delay.
   */
  async #resync(): Promise<void> {
    if (this.#state.status !== 'READY') {
      return;
    }
    try {
      const conversations = await this.#api.listConversations();
      if (conversations.inbox) {
        this.#applyServerWhiteLabel(conversations.inbox);
        if (conversations.inbox.id) {
          this.#inboxId = conversations.inbox.id;
        }
      }
      const acceptingLiveChat =
        conversations.acceptingLiveChat !== undefined
          ? conversations.acceptingLiveChat
          : conversations.inbox?.acceptingLiveChat !== undefined
            ? conversations.inbox.acceptingLiveChat
            : this.#state.acceptingLiveChat;
      this.#patch({ conversations: conversations.items ?? [],
        unread: (conversations.items ?? []).reduce((total, item) => total + (item.visitorUnread ?? 0), 0),
        agentsOnline: conversations.agentsOnline ?? this.#state.agentsOnline,
        aiEnabled: conversations.aiEnabled ?? this.#state.aiEnabled,
        acceptingLiveChat,
        automation: conversations.automation,
        welcomeMessage: conversations.welcomeMessage || this.#state.welcomeMessage,
        offlineMessage: conversations.offlineMessage || this.#state.offlineMessage,
      });
      const id = this.#state.activeId;
      if (!id) {
        return;
      }
      const last = this.#state.messages.filter((message) => message.sequence > 0).at(-1);
      const page = await this.#api.pageMessages(id, { after: last?.sequence ?? 0, limit: PAGE_SIZE });
      // 即使没有新消息，也要吃到坐席回执水位（坐席刚读完时 items 可能为空）。
      this.#patch({
        messages: page.items?.length
          ? mergeMessages(this.#state.messages, page.items.map(toChatMessage))
          : this.#state.messages,
        agentLastReadSequence: Math.max(page.agentLastReadSequence ?? 0, this.#state.agentLastReadSequence),
        agentLastDeliveredSequence: Math.max(
          page.agentLastDeliveredSequence ?? 0,
          this.#state.agentLastDeliveredSequence,
        ),
      });
      if (page.items?.length) {
        this.#markDelivered();
      }
      // 已读仍要求面板打开；送达已在上方独立上报，避免两态粘成一步。
      if (this.#state.open) void this.#markRead();
      const fresh = (conversations.items ?? []).find((item) => item.id === id);
      if (fresh) {
        this.#patch({
          rated: fresh.status === 'RESOLVED' ? (this.#ratingScore(fresh) ?? this.#state.rated) : undefined,
        });
      }
    } catch (error) {
      if (error instanceof ApiError && error.isAuthError) {
        await this.#recoverToken();
      }
    }
  }

  async #refreshActiveSummary(id: string): Promise<void> {
    const conversation = await this.#api.getConversation(id).catch(() => undefined);
    if (!conversation) {
      return;
    }
    const previous = this.#state.conversations.find((item) => item.id === id);
    const merged = { ...conversation, rating: conversation.rating ?? previous?.rating };
    const conversations = this.#state.conversations.map((item) => (item.id === id ? merged : item));
    if (!conversations.some((item) => item.id === id)) {
      conversations.unshift(merged);
    }
    this.#patch({
      conversations,
      rated:
        id === this.#state.activeId
          ? merged.status === 'RESOLVED'
            ? (this.#ratingScore(merged) ?? this.#state.rated)
            : undefined
          : this.#state.rated,
    });
    this.#writeSession({ ...this.#requireSession(), conversations });
  }

  #handleEvent(event: RealtimeEvent): void {
    switch (event.type) {
      case 'message.created': {
        const message = event.data as Message | undefined;
        if (message?.private) return;
        if (!message?.id || !message.conversationId) {
          return;
        }
        // A visitor's own message can arrive over the socket before the POST
        // that sent it has returned. Merging on the server id and on the
        // original local id keeps it from rendering twice.
        const freshEvent = !this.#receivedEvents.has(message.id);
        this.#receivedEvents.add(message.id);
        if(this.#receivedEvents.size > 500) this.#receivedEvents.delete(this.#receivedEvents.values().next().value!);
        if (message.clientMessageId) {
          this.#patch({
            messages: this.#state.messages.filter((item) => item.localId !== message.clientMessageId),
          });
        }
        if (message.conversationId === this.#state.activeId) {
          // Drop the transient streaming bubble now that the real AI message has landed.
          const filtered = this.#state.messages.filter((item) => item.id !== `ai-streaming-${message.conversationId}`);
          this.#patch({ messages: mergeMessages(filtered, [toChatMessage(message)]) });
          this.#markDelivered();
          if (this.#state.open) {
            void this.#markRead();
          }
        }
        const inHost = this.#inHost();
        const hidden = typeof document !== 'undefined' && document.visibilityState === 'hidden';
        const blurred = !inHost && typeof document !== 'undefined' && typeof document.hasFocus === 'function' && !document.hasFocus();
        const viewing = message.conversationId === this.#state.activeId && this.#state.open && !hidden && !blurred;
        if (freshEvent && message.senderType !== 'VISITOR' && !viewing) {
          this.#patch({ unread: this.#state.unread + 1 });
          this.#emit({ type: 'unread', data: { count: this.#state.unread } });
        }
        this.#emit({ type: 'message', data: message });
        const known = this.#state.conversations.find((item) => item.id === message.conversationId);
        if (!known) {
          void this.#resync();
        } else {
          // The preview follows the newest message only. A reply that arrives
          // out of order must not rewind the list.
          const isNewest = message.sequence >= known.lastSequence;
          this.#patch({
            conversations: this.#state.conversations.map((item) =>
              item.id === message.conversationId
                ? {
                    ...item,
                    visitorUnread: freshEvent && message.senderType !== 'VISITOR' && !viewing
                      ? (item.visitorUnread ?? 0) + 1
                      : item.visitorUnread,
                    lastSequence: Math.max(item.lastSequence, message.sequence),
                    lastMessagePreview: isNewest ? message.content.slice(0, 80) : item.lastMessagePreview,
                    lastMessageAt: isNewest ? message.createdAt : item.lastMessageAt,
                    // 已结束的一轮保持结束；客服消息也不会在前端把状态画成重新打开。
                    status:
                      item.status === 'RESOLVED'
                        ? 'RESOLVED'
                        : item.status,
                  }
                : item,
            ),
          });
        }
        break;
      }
      case 'conversation.aiToken': {
        // 流式 AI 回复：后端逐字推送 token，前端累加成一个临时气泡，真实消息到达后由 message.created 替换。
        const token = (event.data as { token?: string } | undefined)?.token;
        const conversationId = event.conversationId;
        if (!conversationId || typeof token !== 'string') {
          break;
        }
        if (conversationId !== this.#state.activeId) {
          break;
        }
        const streamId = `ai-streaming-${conversationId}`;
        const existing = this.#state.messages.find((message) => message.id === streamId);
        const streamMessage: ChatMessage = existing
          ? { ...existing, content: existing.content + token }
          : {
              id: streamId,
              localId: streamId,
              conversationId,
              senderType: 'AGENT',
              // 流式占位跟嵌入入口走，避免访客看到产品内部「AI 助手」。
              senderName: windowTitle(
                this.#options.title,
                this.#state.automation?.channelTitle,
                this.#options.embedded,
              ),
              sequence: 0,
              messageType: 'TEXT',
              content: token,
              attachments: [],
              createdAt: new Date().toISOString(),
              delivery: 'SENT',
              reactions: [],
              metadata: { ai: true, streaming: true },
            };
        this.#patch({ messages: mergeMessages(this.#state.messages, [streamMessage]) });
        break;
      }
      case 'message.updated': {
        // An edit or a recall. The server sends the whole message back with the
        // content already stripped when it was recalled, so the client replaces
        // the row rather than trying to reconstruct what happened.
        const message = event.data as Message | undefined;
        if (message?.private) return;
        if (!message?.id || message.conversationId !== this.#state.activeId) {
          return;
        }
        this.#patch({ messages: mergeMessages(this.#state.messages, [toChatMessage(message)]) });
        this.#emit({ type: 'message-updated', data: message });
        break;
      }
      case 'message.reaction': {
        const data = event.data as
          | { messageId?: string; reactions?: ChatMessage['reactions'] }
          | undefined;
        if (!data?.messageId || event.conversationId !== this.#state.activeId) {
          return;
        }
        this.#patch({ messages: mergeReactions(this.#state.messages, data.messageId, data.reactions ?? []) });
        break;
      }
      case 'message.pinned': {
        const data = event.data as { messageId?: string; pinnedAt?: string | null } | undefined;
        if (!data?.messageId || event.conversationId !== this.#state.activeId) {
          return;
        }
        this.#patch({
          messages: this.#state.messages.map((item) =>
            item.id === data.messageId ? { ...item, pinnedAt: data.pinnedAt ?? undefined } : item,
          ),
        });
        break;
      }
      case 'conversation.created':
      case 'conversation.updated':
      case 'conversation.status':
      case 'conversation.closed': {
        const conversation = event.data as Conversation | undefined;
        if (!conversation?.id) {
          void this.#resync();
          return;
        }
        const exists = this.#state.conversations.some((item) => item.id === conversation.id);
        const conversations = exists
          ? this.#state.conversations.map((item) =>
              item.id === conversation.id
                ? { ...item, ...conversation, rating: conversation.rating ?? item.rating }
                : item,
            )
          : [conversation, ...this.#state.conversations];
        this.#patch({ conversations });
        if (conversation.id === this.#state.activeId) {
          const current = conversations.find((item) => item.id === conversation.id);
          this.#patch({
            rated: conversation.status === 'RESOLVED' ? (this.#ratingScore(current) ?? this.#state.rated) : undefined,
          });
        }
        this.#emit({ type: 'conversation', data: conversation });
        break;
      }
      case 'conversation.rated': {
        const score = Number((event.data as { score?: number } | undefined)?.score);
        const id = event.conversationId;
        if (!id || !(score >= 1 && score <= 5)) {
          break;
        }
        this.#patch({
          conversations: this.#state.conversations.map((item) =>
            item.id === id ? { ...item, rating: score } : item,
          ),
          rated: id === this.#state.activeId ? score : this.#state.rated,
        });
        break;
      }
      case 'conversation.assigned': {
        const data = event.data as { assigneeId?: string } | undefined;
        if (event.conversationId === this.#state.activeId && data?.assigneeId) {
          this.#patch({ rated: this.#state.rated });
        }
        void this.#resync();
        break;
      }
      case 'conversation.transferred': {
        // 转接后仍停在当前聊天。先清掉接单时间，底部「正在接入」不用等整表刷新。
        const data = event.data as { assigneeId?: string; assigneeName?: string } | undefined;
        const id = event.conversationId;
        const name = data?.assigneeName?.trim();
        if (id) {
          this.#patch({
            conversations: this.#state.conversations.map((item) =>
              item.id === id
                ? {
                    ...item,
                    assigneeId: data?.assigneeId || item.assigneeId,
                    assigneeName: name || item.assigneeName,
                    acceptedAt: undefined,
                    handoffRequestedAt: item.handoffRequestedAt || new Date().toISOString(),
                  }
                : item,
            ),
          });
        }
        void this.#resync();
        break;
      }
      case 'conversation.handoff': {
        // 排队、超时重分配都会改接待状态；访客端的「正在转接」提示跟着重拉一次才准。
        void this.#resync();
        break;
      }
      case 'typing': {
        const data = event.data as { actorType?: string; actorName?: string } | undefined;
        if (event.conversationId !== this.#state.activeId || data?.actorType !== 'AGENT') {
          return;
        }
        this.#patch({ agentTyping: true });
        if (this.#typingTimer) {
          clearTimeout(this.#typingTimer);
        }
        this.#typingTimer = setTimeout(() => this.#patch({ agentTyping: false }), TYPING_TTL_MS);
        break;
      }
      case 'conversation.read':
      case 'conversation.delivered': {
        // 坐席回执推过来时本地推进水位；访客自己的送达/已读回声不必重拉整页。
        this.#applyAgentReceipt(event, event.type === 'conversation.read');
        break;
      }
      case 'agent.presence': {
        // 入口频道推送坐席状态；重拉会话列表即可刷新 agentsOnline 副标题。
        void this.#resync();
        break;
      }
      default:
        break;
      }
  }

  #resolveAttachments(saved: Message, optimistic: ChatMessage): Message['attachments'] {
    if (saved.attachments?.length) {
      return saved.attachments;
    }
    // The save response can race the attachment link read; fall back to what we
    // already know locally so the thumbnail does not disappear.
    const known = this.#state.messages.find((message) => message.localId === optimistic.localId);
    return known?.attachments.length ? (known.attachments as Message['attachments']) : saved.attachments;
  }

  #failMessage(localIdValue: string, error: unknown): void {
    const message = error instanceof Error ? error.message : '发送失败';
    this.#patch({
      messages: this.#state.messages.map((item) =>
        item.localId === localIdValue ? { ...item, delivery: 'FAILED', error: message } : item,
      ),
    });
  }

  /** Re-bootstraps silently when the visitor token has expired mid-session. */
  async #recoverToken(): Promise<void> {
    try {
      await this.#bootstrap();
    } catch {
      this.#patch({ status: 'FAILED', error: '登录状态已过期，请刷新页面' });
    }
  }

  /** 已结束且分数在 1 到 5 时，才当作已经评过。 */
  #ratingScore(conversation: Conversation | undefined): number | undefined {
    if (!conversation || conversation.status !== 'RESOLVED') {
      return undefined;
    }
    const score = conversation.rating;
    return typeof score === 'number' && score >= 1 && score <= 5 ? score : undefined;
  }

  /**
   * iframe 宿主或带原生 bridge 的 App 顶层 WebView。后者没被点按前拿不到原生焦点，
   * document.hasFocus() 恒为 false，不能据此判定访客没在看。
   */
  #inHost(): boolean {
    if (typeof window !== 'undefined' && window.parent !== window) return true;
    return typeof this.#options.bridge?.postMessage === 'function';
  }

  #pickActive(conversations: Conversation[]): string | undefined {
    if (this.#options.conversationId) {
      const pinned = conversations.find((item) => item.id === this.#options.conversationId);
      if (pinned && pinned.status !== 'RESOLVED') {
        return pinned.id;
      }
      // 指定打开的是已结束会话时，不改去另一条进行中的。
      return undefined;
    }
    const open = conversations.find((item) => item.status !== 'RESOLVED');
    if (open) {
      return open.id;
    }
    // 列表按最后消息时间倒序。没有进行中的会话时，打开最近一轮已结束的，
    // 访客从外面进来才能看到结束原因，而不是一条空白新会话。
    return conversations.find((item) => item.status === 'RESOLVED')?.id;
  }

  #resubscribe(): void {
    for (const conversation of this.#state.conversations.slice(0, 10)) {
      this.#socket.subscribe(conversation.id);
    }
  }

  #emit(event: { type: string; data?: unknown }): void {
    this.emitHost(event);
  }

  /** Publishes an event to onEvent, native bridge, and iframe parent. */
  emitHost(event: { type: string; data?: unknown }): void {
    const envelope = { source: 'tongyu', ...event };
    this.#options.onEvent?.(event as never);
    this.#options.bridge?.postMessage?.(JSON.stringify(envelope));
    if (typeof window !== 'undefined' && window.parent && window.parent !== window) {
      const target = this.#options.parentOrigin || '*';
      try {
        window.parent.postMessage(envelope, target);
      } catch {
        // Cross-origin parentOrigin misconfiguration must not break chat.
      }
    }
  }

  #patch(partial: Partial<Snapshot>): void {
    this.#state = { ...this.#state, ...partial };
    for (const listener of this.#listeners) {
      listener(this.#state);
    }
  }

  #storageKey(): string {
    const signed = this.#options.identityToken || this.#options.bridge?.getVisitor?.()?.identityToken;
    // 退出业务账号后匿名组件不能读取之前的登录聊天会话。
    return `${this.#options.storage}.${this.#options.inboxKey}.${signed ? 'signed' : this.#options.externalId || 'guest'}`;
  }

  #readSession(): StoredSession | undefined {
    if (!this.#options.storage || typeof localStorage === 'undefined') {
      return undefined;
    }
    try {
      const raw = localStorage.getItem(this.#storageKey());
      if (!raw) {
        return undefined;
      }
      const parsed = JSON.parse(raw) as StoredSession;
      if (!parsed.token || !parsed.expiresAt || parsed.expiresAt < Date.now()) {
        return undefined;
      }
      return parsed;
    } catch {
      return undefined;
    }
  }

  #writeSession(session: StoredSession): void {
    if (!this.#options.storage || typeof localStorage === 'undefined') {
      return;
    }
    try {
      localStorage.setItem(this.#storageKey(), JSON.stringify(session));
    } catch {
      // Private mode or a full quota: the session simply is not remembered.
    }
  }

  #requireSession(): StoredSession {
    return (
      this.#readSession() ?? {
        visitorId: '',
        token: this.#api.token,
        expiresAt: Date.now() + 3_600_000,
        conversations: this.#state.conversations,
      }
    );
  }
}
