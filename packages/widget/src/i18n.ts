export type WidgetLang = 'zh' | 'en';

export interface WidgetStrings {
  defaultTitle: string;
  defaultEmbeddedTitle: string;
  defaultSubtitle: string;
  placeholder: string;
  searchPlaceholder: string;
  closeSearch: string;
  backToList: string;
  back: string;
  minimize: string;
  close: string;
  typing: string;
  cancelQuote: string;
  voice: string;
  keyboard: string;
  holdToTalk: string;
  send: string;
  moreAttachments: string;
  emoji: string;
  image: string;
  camera: string;
  file: string;
  history: string;
  swipeUpCancel: string;
  copy: string;
  quote: string;
  download: string;
  langToggleLabel: string;
  langToggleTitle: string;
  waitingNamed: (name: string) => string;
  waitingGeneric: string;
  poweredByPrefix: string;
  brandName: string;
  today: string;
  yesterday: string;
  formatDate: (date: Date) => string;
  emojiPickerLabel: string;
  emojiCategoriesLabel: string;
  emojiPopoverTitle: string;
  emojiClickHint: string;
  emojiFrequentLabel: string;
  emojiCatSmileys: string;
  emojiCatMood: string;
  emojiCatGestures: string;
  emojiCatDaily: string;
  statusConnecting: string;
  statusConnectFailed: string;
  statusOfflineDefault: string;
  statusReconnecting: string;
  statusEnded: string;
  statusTransferring: string;
  statusOnline: string;
  statusOffline: string;
  guideTitleDefault: string;
  welcomeGreeting: (brand: string) => string;
  welcomeFallback: string;
  loadingMessages: string;
  loadEarlierMessages: string;
  newMessagesDivider: string;
  autoReplyBadge: string;
  messageRecalled: string;
  sending: string;
  sendFailed: string;
  retry: string;
  edited: string;
  pinned: string;
  forwarded: string;
  aiBadgeTitle: string;
  aiNote: string;
  handoffToAgent: string;
  tagImage: string;
  tagVoice: string;
  tagFile: string;
  tagMedia: string;
  quoteReply: string;
  receiptUnread: string;
  receiptRead: string;
  receiptDelivered: string;
  meLabel: string;
  agentLabel: string;
  productImageAlt: string;
  orderNumberLabel: (num: string) => string;
  viewOrder: string;
  viewProduct: string;
  imageFallback: string;
  loadFailedRetry: string;
  voiceLabel: string;
  viewImage: string;
  clickToZoom: string;
  quotePrefix: (label: string) => string;
  searchHeading: string;
  searchHint: string;
  searching: string;
  searchEmpty: (query: string) => string;
  searchCount: (count: number) => string;
  pinnedCount: (count: number) => string;
  viewPinnedMessage: string;
  ratingThanks: (score: number) => string;
  ratingScoreTitle: (score: number) => string;
  ratingPrompt: string;
  conversationEnded: string;
  restartConversation: string;
  micNotSupported: string;
  micCancelled: string;
  micNotStarted: string;
  micHoldUntilRecording: string;
  holdReleaseCancel: string;
  micOpening: string;
  micNoSound: string;
  micRecording: string;
  holdReleaseCancelTip: string;
  micOpeningTip: string;
  micNoSoundTip: string;
  micRecordingTip: string;
  micPermissionDenied: string;
  micCannotStart: string;
  micTooShort: string;
  micNoAudio: string;
  reactionLabels: Record<string, string>;
}

const ZH: WidgetStrings = {
  defaultTitle: 'KeenChat 在线客服',
  defaultEmbeddedTitle: '在线客服',
  defaultSubtitle: '售前与技术工程师在线',
  placeholder: '请简述您的部署或合作需求...',
  searchPlaceholder: '搜索本会话的聊天记录',
  closeSearch: '关闭搜索',
  backToList: '返回会话列表',
  back: '返回',
  minimize: '最小化',
  close: '关闭',
  typing: '对方正在输入…',
  cancelQuote: '取消引用',
  voice: '语音',
  keyboard: '键盘',
  holdToTalk: '按住 说话',
  send: '发送',
  moreAttachments: '图片和文件',
  emoji: '表情',
  image: '图片',
  camera: '拍照',
  file: '文件',
  history: '聊天记录',
  swipeUpCancel: '手指上滑，取消发送',
  copy: '复制',
  quote: '引用',
  download: '下载',
  langToggleLabel: 'EN',
  langToggleTitle: 'Switch to English',
  waitingNamed: (name) => `客服「${name}」正在接入，请稍候…`,
  waitingGeneric: '正在为您转接人工客服，请稍候…',
  poweredByPrefix: '技术支持',
  brandName: 'KeenChat',
  today: '今天',
  yesterday: '昨天',
  formatDate: (date) => `${date.getFullYear()}年${date.getMonth() + 1}月${date.getDate()}日`,
  emojiPickerLabel: '选择表情',
  emojiCategoriesLabel: '表情分类',
  emojiPopoverTitle: '快捷表情',
  emojiClickHint: '点击插入',
  emojiFrequentLabel: '常用表情',
  emojiCatSmileys: '笑脸',
  emojiCatMood: '商务',
  emojiCatGestures: '手势',
  emojiCatDaily: '庆祝',
  statusConnecting: '正在连接…',
  statusConnectFailed: '连接失败',
  statusOfflineDefault: '当前离线，留言稍后回复',
  statusReconnecting: '正在重连…',
  statusEnded: '已结束',
  statusTransferring: '转接中',
  statusOnline: '在线',
  statusOffline: '离线',
  guideTitleDefault: '你可能想了解',
  welcomeGreeting: (brand) => `您好，欢迎来到 ${brand}！`,
  welcomeFallback: '我们很高兴为您服务，请问有什么可以帮您？',
  loadingMessages: '正在加载消息…',
  loadEarlierMessages: '加载更早的消息',
  newMessagesDivider: '以下为新消息',
  autoReplyBadge: '自动回复',
  messageRecalled: '该消息已被撤回',
  sending: '发送中…',
  sendFailed: '发送失败',
  retry: '重试',
  edited: '已编辑',
  pinned: '已置顶',
  forwarded: '转发的消息',
  aiBadgeTitle: '由 AI 自动生成的内容',
  aiNote: '由 AI 生成，仅供参考',
  handoffToAgent: '转人工',
  tagImage: '[图片]',
  tagVoice: '[语音]',
  tagFile: '[文件]',
  tagMedia: '[图片/文件]',
  quoteReply: '引用回复',
  receiptUnread: '未读',
  receiptRead: '已读',
  receiptDelivered: '已送达',
  meLabel: '我',
  agentLabel: '客服',
  productImageAlt: '商品图片',
  orderNumberLabel: (num) => `订单号：${num}`,
  viewOrder: '查看订单',
  viewProduct: '查看商品',
  imageFallback: '图片',
  loadFailedRetry: '加载失败，点击重试',
  voiceLabel: '语音',
  viewImage: '查看图片',
  clickToZoom: '点击查看大图',
  quotePrefix: (label) => `引用 ${label}`,
  searchHeading: '查找聊天记录',
  searchHint: '输入关键词搜索当前会话，按回车立即查找。',
  searching: '搜索中…',
  searchEmpty: (query) => `没有找到包含“${query}”的消息`,
  searchCount: (count) => `找到 ${count} 条消息`,
  pinnedCount: (count) => `${count} 条置顶`,
  viewPinnedMessage: '查看置顶消息',
  ratingThanks: (score) => `感谢评价，已记录 ${score} 星`,
  ratingScoreTitle: (score) => `${score} 分`,
  ratingPrompt: '本次服务是否解决了您的问题？',
  conversationEnded: '本次会话已结束',
  restartConversation: '重新发起',
  micNotSupported: '此浏览器不支持录音，请使用 Chrome 或 Edge，并通过 HTTPS 或 localhost 访问',
  micCancelled: '已取消',
  micNotStarted: '录音没开始，请重新按住说话',
  micHoldUntilRecording: '请按住，直到显示正在录音',
  holdReleaseCancel: '松开 取消',
  micOpening: '正在打开麦克风',
  micNoSound: '未检测到声音',
  micRecording: '正在录音',
  holdReleaseCancelTip: '松开手指，取消发送',
  micOpeningTip: '正在打开麦克风，请继续按住',
  micNoSoundTip: '未检测到声音，请靠近麦克风说话',
  micRecordingTip: '正在录音，松手即可发送',
  micPermissionDenied: '无法访问麦克风，请检查浏览器权限',
  micCannotStart: '无法开始录音',
  micTooShort: '说话时间太短',
  micNoAudio: '没有录到声音，请检查麦克风',
  reactionLabels: {
    '👍': '赞',
    '👎': '踩',
    '😀': '开心',
    '🎉': '庆祝',
    '❤️': '喜欢',
    '🙏': '感谢',
    '😅': '尴尬',
    '😢': '难过',
    '🔥': '重要',
    '✅': '已确认',
  },
};

const EN: WidgetStrings = {
  defaultTitle: 'KeenChat Support',
  defaultEmbeddedTitle: 'Live Support',
  defaultSubtitle: 'Sales & Engineering Online',
  placeholder: 'Ask about deployment or pricing...',
  searchPlaceholder: 'Search messages in this chat',
  closeSearch: 'Close search',
  backToList: 'Back to conversations',
  back: 'Back',
  minimize: 'Minimize',
  close: 'Close',
  typing: 'Agent is typing…',
  cancelQuote: 'Cancel reply',
  voice: 'Voice',
  keyboard: 'Keyboard',
  holdToTalk: 'Hold to talk',
  send: 'Send',
  moreAttachments: 'Images & files',
  emoji: 'Emoji',
  image: 'Photo',
  camera: 'Camera',
  file: 'File',
  history: 'History',
  swipeUpCancel: 'Slide up to cancel',
  copy: 'Copy',
  quote: 'Reply',
  download: 'Download',
  langToggleLabel: '中',
  langToggleTitle: '切换为中文',
  waitingNamed: (name) => `Agent "${name}" is joining, please wait…`,
  waitingGeneric: 'Connecting you to a live agent, please wait…',
  poweredByPrefix: 'Powered by',
  brandName: 'KeenChat',
  today: 'Today',
  yesterday: 'Yesterday',
  formatDate: (date) =>
    date.toLocaleDateString('en-US', { year: 'numeric', month: 'short', day: 'numeric' }),
  emojiPickerLabel: 'Choose emoji',
  emojiCategoriesLabel: 'Emoji categories',
  emojiPopoverTitle: 'Express Reactions',
  emojiClickHint: 'Click to insert',
  emojiFrequentLabel: 'Frequently Used',
  emojiCatSmileys: 'Smileys',
  emojiCatMood: 'Business',
  emojiCatGestures: 'Gestures',
  emojiCatDaily: 'Celebration',
  statusConnecting: 'Connecting…',
  statusConnectFailed: 'Connection failed',
  statusOfflineDefault: 'Currently offline, leave a message',
  statusReconnecting: 'Reconnecting…',
  statusEnded: 'Ended',
  statusTransferring: 'Transferring',
  statusOnline: 'Online',
  statusOffline: 'Offline',
  guideTitleDefault: 'Frequently Asked',
  welcomeGreeting: (brand) => `Welcome to ${brand}!`,
  welcomeFallback: 'We are glad to help. How can we assist you today?',
  loadingMessages: 'Loading messages…',
  loadEarlierMessages: 'Load earlier messages',
  newMessagesDivider: 'New messages below',
  autoReplyBadge: 'Auto-reply',
  messageRecalled: 'This message was recalled',
  sending: 'Sending…',
  sendFailed: 'Failed to send',
  retry: 'Retry',
  edited: 'Edited',
  pinned: 'Pinned',
  forwarded: 'Forwarded message',
  aiBadgeTitle: 'AI-generated content',
  aiNote: 'AI-generated, for reference only',
  handoffToAgent: 'Talk to Agent',
  tagImage: '[Image]',
  tagVoice: '[Voice]',
  tagFile: '[File]',
  tagMedia: '[Media]',
  quoteReply: 'Quote reply',
  receiptUnread: 'Unread',
  receiptRead: 'Read',
  receiptDelivered: 'Delivered',
  meLabel: 'Me',
  agentLabel: 'Agent',
  productImageAlt: 'Product image',
  orderNumberLabel: (num) => `Order: ${num}`,
  viewOrder: 'View Order',
  viewProduct: 'View Product',
  imageFallback: 'Image',
  loadFailedRetry: 'Failed to load, click to retry',
  voiceLabel: 'Voice',
  viewImage: 'View image',
  clickToZoom: 'Click to enlarge',
  quotePrefix: (label) => `Replying to ${label}`,
  searchHeading: 'Search Chat History',
  searchHint: 'Enter keywords and press Enter to search this conversation.',
  searching: 'Searching…',
  searchEmpty: (query) => `No messages matching "${query}"`,
  searchCount: (count) => `${count} message${count === 1 ? '' : 's'} found`,
  pinnedCount: (count) => `${count} pinned`,
  viewPinnedMessage: 'View pinned message',
  ratingThanks: (score) => `Thanks for rating ${score} star${score === 1 ? '' : 's'}`,
  ratingScoreTitle: (score) => `${score} star${score === 1 ? '' : 's'}`,
  ratingPrompt: 'Did this conversation solve your issue?',
  conversationEnded: 'Conversation ended',
  restartConversation: 'Start New Chat',
  micNotSupported: 'Voice recording is not supported in this browser. Please use Chrome or Edge over HTTPS or localhost.',
  micCancelled: 'Cancelled',
  micNotStarted: 'Recording did not start, please hold again',
  micHoldUntilRecording: 'Keep holding until recording starts',
  holdReleaseCancel: 'Release to cancel',
  micOpening: 'Opening microphone',
  micNoSound: 'No sound detected',
  micRecording: 'Recording',
  holdReleaseCancelTip: 'Release finger to cancel',
  micOpeningTip: 'Opening microphone, keep holding',
  micNoSoundTip: 'No sound detected, speak closer to the mic',
  micRecordingTip: 'Recording, release to send',
  micPermissionDenied: 'Cannot access microphone, check browser permissions',
  micCannotStart: 'Unable to start recording',
  micTooShort: 'Recording is too short',
  micNoAudio: 'No audio captured, check your microphone',
  reactionLabels: {
    '👍': 'Like',
    '👎': 'Dislike',
    '😀': 'Happy',
    '🎉': 'Celebrate',
    '❤️': 'Love',
    '🙏': 'Thanks',
    '😅': 'Awkward',
    '😢': 'Sad',
    '🔥': 'Important',
    '✅': 'Confirmed',
  },
};

export function normalizeLang(raw?: string): WidgetLang {
  const clean = (raw || '').trim().toLowerCase();
  if (clean.startsWith('en')) return 'en';
  if (clean.startsWith('zh')) return 'zh';
  return 'zh';
}

/**
 * 解析组件初始语言：当宿主页面显式指定 locale 且与上一页不同时以当前页面语言为准，
 * 同一页面内手动点击切换按钮则保存在 sessionStorage 供刷新沿用。
 */
export function loadSavedWidgetLang(storagePrefix: string, explicitLocale?: string): WidgetLang {
  const hasExplicit = Boolean(explicitLocale && explicitLocale.trim() !== '');
  const normalizedExplicit = hasExplicit ? normalizeLang(explicitLocale) : null;
  if (storagePrefix && typeof window !== 'undefined') {
    try {
      const prevExplicit = window.sessionStorage.getItem(`${storagePrefix}.explicit`);
      if (normalizedExplicit) {
        if (prevExplicit !== normalizedExplicit) {
          window.sessionStorage.setItem(`${storagePrefix}.explicit`, normalizedExplicit);
          window.sessionStorage.removeItem(`${storagePrefix}.lang`);
          return normalizedExplicit;
        }
      }
      const saved = window.sessionStorage.getItem(`${storagePrefix}.lang`);
      if (saved === 'en' || saved === 'zh') return saved;
    } catch {
      // ignore storage errors
    }
  }
  if (normalizedExplicit) {
    return normalizedExplicit;
  }
  if (typeof window !== 'undefined') {
    try {
      const urlLang = new URLSearchParams(window.location.search).get('lang');
      if (urlLang) return normalizeLang(urlLang);
    } catch {
      // ignore
    }
  }
  return 'zh';
}

/** 保存用户在当前会话内手动切换的语言偏好。 */
export function saveWidgetLang(storagePrefix: string, lang: WidgetLang): void {
  if (!storagePrefix || typeof window === 'undefined') return;
  try {
    window.sessionStorage.setItem(`${storagePrefix}.lang`, lang);
  } catch {
    // ignore
  }
}

export function widgetStrings(lang: WidgetLang): WidgetStrings {
  return lang === 'en' ? EN : ZH;
}
