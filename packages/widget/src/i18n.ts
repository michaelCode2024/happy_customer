export type WidgetLang = 'en' | 'zh' | 'es' | 'ja' | 'ko' | 'pt';

export interface WidgetLangOption {
  code: WidgetLang;
  label: string;
}

/** 支持的 6 语种访客端界面配置清单。 */
export const WIDGET_LANGS: readonly WidgetLangOption[] = [
  { code: 'en', label: 'English' },
  { code: 'zh', label: '简体中文' },
  { code: 'es', label: 'Español' },
  { code: 'ja', label: '日本語' },
  { code: 'ko', label: '한국어' },
  { code: 'pt', label: 'Português' },
];

const WIDGET_LANG_SUB_NAMES: Record<WidgetLang, Record<WidgetLang, string>> = {
  zh: { en: '英语', zh: '', es: '西班牙语', ja: '日语', ko: '韩语', pt: '葡萄牙语' },
  en: { en: '', zh: 'Chinese', es: 'Spanish', ja: 'Japanese', ko: 'Korean', pt: 'Portuguese' },
  es: { en: 'Inglés', zh: 'Chino', es: '', ja: 'Japonés', ko: 'Coreano', pt: 'Portugués' },
  ja: { en: '英語', zh: '中国語', es: 'スペイン語', ja: '', ko: '韓国語', pt: 'ポルトガル語' },
  ko: { en: '영어', zh: '중국어', es: '스페인어', ja: '일본어', ko: '', pt: '포르투갈어' },
  pt: { en: 'Inglês', zh: 'Chinês', es: 'Espanhol', ja: 'Japonês', ko: 'Coreano', pt: '' },
};

/**
 * Returns the translated secondary language name in the currently selected UI language,
 * or an empty string when the target language matches the active UI language.
 */
export function getWidgetLangSubLabel(targetCode: WidgetLang, uiLang: WidgetLang): string {
  return WIDGET_LANG_SUB_NAMES[uiLang]?.[targetCode] ?? '';
}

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
  uploadingAttachments: (count: number) => string;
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
  messageActions: string;
  uploadFailed: string;
  networkUploadFailed: string;
  uploadAborted: string;
  networkErrorRetry: string;
  requestFailed: string;
  turnstileLoadFailed: string;
  turnstileNotReady: string;
  turnstileTimeout: string;
  turnstileIncomplete: string;
  turnstileExpired: string;
  turnstileInitFailed: string;
  micAuthTimeout: string;
  initFailed: string;
  createConversationFailed: string;
  createConversationFailedRetry: string;
  searchFailed: string;
  startConversationFirst: string;
  voiceMessageLabel: string;
  voiceSendFailed: string;
  /** Banner text shown above the composer when live chat is offline. */
  offlineBarText: string;
  /** Action label opening the offline leave-a-message / ticket form. */
  offlineLeaveMessage: string;
  /** Heading for the offline leave-a-message / ticket card. */
  ticketTitle: string;
  /** Supporting description shown below the offline ticket heading. */
  ticketSubtitle: string;
  /** Form label for the visitor's name field. */
  ticketNameLabel: string;
  /** Placeholder text for the visitor's name field. */
  ticketNamePlaceholder: string;
  /** Form label for the visitor's email or phone contact field. */
  ticketContactLabel: string;
  /** Placeholder text for the visitor's email or phone contact field. */
  ticketContactPlaceholder: string;
  /** Form label for the ticket subject field. */
  ticketSubjectLabel: string;
  /** Placeholder text for the ticket subject field. */
  ticketSubjectPlaceholder: string;
  /** Form label for the detailed question textarea. */
  ticketQuestionLabel: string;
  /** Placeholder text for the detailed question textarea. */
  ticketQuestionPlaceholder: string;
  /** Primary submit button label for the offline ticket form. */
  ticketSubmit: string;
  /** Loading state label while the offline ticket request is in flight. */
  ticketSubmitting: string;
  /** Navigation button label returning from the ticket form to the chat thread. */
  ticketBackToChat: string;
  /** Validation hint shown when required ticket fields are empty. */
  ticketValidationRequired: string;
  /** Fallback error message when ticket submission fails. */
  ticketSubmitFailed: string;
  /** Confirmation card heading displayed after ticket creation succeeds. */
  ticketSuccessTitle: string;
  /** Confirmation card body text displayed after ticket creation succeeds. */
  ticketSuccessDesc: string;
  /** Label prefixing the returned ticket reference number. */
  ticketNoLabel: string;
  /** Secondary button label allowing the visitor to submit another ticket. */
  ticketSubmitAnother: string;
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
  langToggleLabel: 'ZH',
  langToggleTitle: '切换语言',
  uploadingAttachments: (count) => `正在发送 ${count} 个附件…`,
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
  micNotSupported: '当前浏览器环境不支持语音录制，请使用 HTTPS 安全连接下的主流浏览器访问',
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
  messageActions: '消息操作',
  uploadFailed: '上传失败',
  networkUploadFailed: '网络异常，上传失败',
  uploadAborted: '上传已取消',
  networkErrorRetry: '网络异常，请检查网络后重试',
  requestFailed: '请求失败',
  turnstileLoadFailed: '安全验证组件加载失败',
  turnstileNotReady: '安全验证组件未就绪，请重试',
  turnstileTimeout: '安全验证超时，请重试',
  turnstileIncomplete: '安全验证未完成，请重试',
  turnstileExpired: '安全验证已过期，请重试',
  turnstileInitFailed: '安全验证初始化失败，请重试',
  micAuthTimeout: '麦克风授权未完成，请允许访问或使用支持录音的浏览器',
  initFailed: '初始化失败',
  createConversationFailed: '创建会话失败',
  createConversationFailedRetry: '创建会话失败，请重试',
  searchFailed: '搜索失败',
  startConversationFirst: '请先发送一条消息以开始对话',
  voiceMessageLabel: '语音消息',
  voiceSendFailed: '语音发送失败',
  offlineBarText: '当前客服离线或非服务时段',
  offlineLeaveMessage: '留言 / 提交工单',
  ticketTitle: '离线留言 / 提交工单',
  ticketSubtitle: '请留下您的联系方式与问题，客服上线后将第一时间回复。',
  ticketNameLabel: '您的称呼',
  ticketNamePlaceholder: '请输入您的姓名或称呼',
  ticketContactLabel: '联系邮箱或手机号',
  ticketContactPlaceholder: 'name@example.com 或手机号',
  ticketSubjectLabel: '问题主题',
  ticketSubjectPlaceholder: '简要概括您的咨询主题',
  ticketQuestionLabel: '详细问题',
  ticketQuestionPlaceholder: '请详细描述您的问题或需求…',
  ticketSubmit: '提交工单',
  ticketSubmitting: '正在提交…',
  ticketBackToChat: '返回会话',
  ticketValidationRequired: '请填写称呼、联系方式以及问题描述',
  ticketSubmitFailed: '提交失败，请稍后重试',
  ticketSuccessTitle: '工单已提交',
  ticketSuccessDesc: '我们已收到您的留言，客服团队将尽快与您联系。',
  ticketNoLabel: '工单编号',
  ticketSubmitAnother: '再提交一条',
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
  langToggleLabel: 'EN',
  langToggleTitle: 'Switch language',
  uploadingAttachments: (count) => `Sending ${count} attachment${count === 1 ? '' : 's'}…`,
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
  micNotSupported: 'Voice recording requires a supported browser over a secure HTTPS connection.',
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
  messageActions: 'Message actions',
  uploadFailed: 'Upload failed',
  networkUploadFailed: 'Network error, upload failed',
  uploadAborted: 'Upload cancelled',
  networkErrorRetry: 'Network error. Please check your connection and try again.',
  requestFailed: 'Request failed',
  turnstileLoadFailed: 'Security verification failed to load',
  turnstileNotReady: 'Security verification is not ready. Please try again.',
  turnstileTimeout: 'Security verification timed out. Please try again.',
  turnstileIncomplete: 'Security verification was not completed. Please try again.',
  turnstileExpired: 'Security verification expired. Please try again.',
  turnstileInitFailed: 'Security verification could not start. Please try again.',
  micAuthTimeout: 'Microphone authorization timed out. Please allow access or use a supported browser.',
  initFailed: 'Initialization failed',
  createConversationFailed: 'Failed to start conversation',
  createConversationFailedRetry: 'Failed to start conversation. Please try again.',
  searchFailed: 'Search failed',
  startConversationFirst: 'Please send a message first to start the conversation.',
  voiceMessageLabel: 'Voice message',
  voiceSendFailed: 'Failed to send voice message',
  offlineBarText: 'Our team is currently offline',
  offlineLeaveMessage: 'Leave a message',
  ticketTitle: 'Leave a Message / Submit Ticket',
  ticketSubtitle: 'Share your contact details and question, and our team will reply as soon as we are back online.',
  ticketNameLabel: 'Your Name',
  ticketNamePlaceholder: 'Enter your name',
  ticketContactLabel: 'Email or Phone',
  ticketContactPlaceholder: 'name@example.com or phone number',
  ticketSubjectLabel: 'Subject',
  ticketSubjectPlaceholder: 'Brief summary of your question',
  ticketQuestionLabel: 'Question / Details',
  ticketQuestionPlaceholder: 'Describe how we can help you…',
  ticketSubmit: 'Submit Ticket',
  ticketSubmitting: 'Submitting…',
  ticketBackToChat: 'Back to chat',
  ticketValidationRequired: 'Please enter your name, contact info, and question.',
  ticketSubmitFailed: 'Failed to submit ticket. Please try again.',
  ticketSuccessTitle: 'Ticket Submitted',
  ticketSuccessDesc: 'We have received your message and will follow up shortly.',
  ticketNoLabel: 'Ticket No.',
  ticketSubmitAnother: 'Submit Another',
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

const ES: WidgetStrings = {
  ...EN,
  defaultTitle: 'Soporte KeenChat',
  defaultEmbeddedTitle: 'Soporte en Vivo',
  defaultSubtitle: 'Ventas y Soporte en Línea',
  placeholder: 'Escribe tu consulta...',
  searchPlaceholder: 'Buscar mensajes en este chat',
  closeSearch: 'Cerrar búsqueda',
  backToList: 'Volver a conversaciones',
  back: 'Volver',
  minimize: 'Minimizar',
  close: 'Cerrar',
  typing: 'El agente está escribiendo…',
  cancelQuote: 'Cancelar respuesta',
  voice: 'Voz',
  keyboard: 'Teclado',
  holdToTalk: 'Mantén para hablar',
  send: 'Enviar',
  moreAttachments: 'Imágenes y archivos',
  emoji: 'Emoji',
  image: 'Foto',
  camera: 'Cámara',
  file: 'Archivo',
  history: 'Historial',
  swipeUpCancel: 'Desliza arriba para cancelar',
  copy: 'Copiar',
  quote: 'Responder',
  download: 'Descargar',
  langToggleLabel: 'ES',
  langToggleTitle: 'Cambiar idioma',
  uploadingAttachments: (count) => `Enviando ${count} archivo${count === 1 ? '' : 's'}…`,
  waitingNamed: (name) => `El agente "${name}" se está conectando…`,
  waitingGeneric: 'Conectando con un agente humano…',
  poweredByPrefix: 'Con tecnología de',
  today: 'Hoy',
  yesterday: 'Ayer',
  formatDate: (date) =>
    date.toLocaleDateString('es-ES', { year: 'numeric', month: 'short', day: 'numeric' }),
  emojiPickerLabel: 'Elegir emoji',
  emojiPopoverTitle: 'Reacciones rápidas',
  emojiClickHint: 'Clic para insertar',
  emojiFrequentLabel: 'Frecuentes',
  emojiCatSmileys: 'Caritas',
  emojiCatMood: 'Negocios',
  emojiCatGestures: 'Gestos',
  emojiCatDaily: 'Celebración',
  statusConnecting: 'Conectando…',
  statusConnectFailed: 'Error de conexión',
  statusOfflineDefault: 'Desconectado, deja un mensaje',
  statusReconnecting: 'Reconectando…',
  statusEnded: 'Finalizado',
  statusTransferring: 'Transfiriendo',
  statusOnline: 'En línea',
  statusOffline: 'Desconectado',
  guideTitleDefault: 'Preguntas frecuentes',
  welcomeGreeting: (brand) => `¡Bienvenido a ${brand}!`,
  welcomeFallback: 'Estamos aquí para ayudarte. ¿En qué podemos asistirte hoy?',
  loadingMessages: 'Cargando mensajes…',
  loadEarlierMessages: 'Cargar mensajes anteriores',
  newMessagesDivider: 'Mensajes nuevos abajo',
  autoReplyBadge: 'Respuesta automática',
  messageRecalled: 'Mensaje retirado',
  sending: 'Enviando…',
  sendFailed: 'Error al enviar',
  retry: 'Reintentar',
  edited: 'Editado',
  pinned: 'Fijado',
  forwarded: 'Reenviado',
  aiBadgeTitle: 'Contenido generado por IA',
  aiNote: 'Generado por IA, solo como referencia',
  handoffToAgent: 'Hablar con un agente',
  tagImage: '[Imagen]',
  tagVoice: '[Voz]',
  tagFile: '[Archivo]',
  tagMedia: '[Multimedia]',
  quoteReply: 'Responder cita',
  receiptUnread: 'No leído',
  receiptRead: 'Leído',
  receiptDelivered: 'Entregado',
  meLabel: 'Yo',
  agentLabel: 'Agente',
  viewOrder: 'Ver pedido',
  viewProduct: 'Ver producto',
  imageFallback: 'Imagen',
  loadFailedRetry: 'Error al cargar, haz clic para reintentar',
  voiceLabel: 'Voz',
  viewImage: 'Ver imagen',
  clickToZoom: 'Clic para ampliar',
  quotePrefix: (label) => `Respondiendo a ${label}`,
  searchHeading: 'Buscar historial',
  searchHint: 'Escribe palabras clave y pulsa Enter para buscar.',
  searching: 'Buscando…',
  searchEmpty: (query) => `No hay mensajes con "${query}"`,
  searchCount: (count) => `${count} mensaje${count === 1 ? '' : 's'} encontrado${count === 1 ? '' : 's'}`,
  pinnedCount: (count) => `${count} fijado${count === 1 ? '' : 's'}`,
  viewPinnedMessage: 'Ver mensaje fijado',
  ratingThanks: (score) => `Gracias por calificar con ${score} estrella${score === 1 ? '' : 's'}`,
  ratingScoreTitle: (score) => `${score} estrella${score === 1 ? '' : 's'}`,
  ratingPrompt: '¿Esta conversación resolvió tu consulta?',
  conversationEnded: 'Conversación finalizada',
  restartConversation: 'Iniciar nuevo chat',
  micNotSupported: 'La grabación de voz requiere un navegador compatible bajo una conexión HTTPS segura.',
  messageActions: 'Acciones de mensaje',
  uploadFailed: 'Error al subir',
  networkUploadFailed: 'Error de red, fallo al subir',
  uploadAborted: 'Subida cancelada',
  networkErrorRetry: 'Error de red. Verifica tu conexión e inténtalo de nuevo.',
  requestFailed: 'Error en la solicitud',
  turnstileLoadFailed: 'No se pudo cargar la verificación de seguridad',
  turnstileNotReady: 'La verificación de seguridad no está lista. Inténtalo de nuevo.',
  turnstileTimeout: 'La verificación de seguridad expiró. Inténtalo de nuevo.',
  turnstileIncomplete: 'La verificación de seguridad no se completó. Inténtalo de nuevo.',
  turnstileExpired: 'La verificación de seguridad caducó. Inténtalo de nuevo.',
  turnstileInitFailed: 'No se pudo iniciar la verificación de seguridad. Inténtalo de nuevo.',
  micAuthTimeout: 'La autorización del micrófono expiró. Permite el acceso o usa un navegador compatible.',
  initFailed: 'Error de inicialización',
  createConversationFailed: 'No se pudo iniciar la conversación',
  createConversationFailedRetry: 'No se pudo iniciar la conversación. Inténtalo de nuevo.',
  searchFailed: 'Error en la búsqueda',
  startConversationFirst: 'Envía un mensaje primero para iniciar la conversación.',
  voiceMessageLabel: 'Mensaje de voz',
  voiceSendFailed: 'Error al enviar el mensaje de voz',
  offlineBarText: 'Nuestro equipo está desconectado ahora',
  offlineLeaveMessage: 'Dejar un mensaje',
  ticketTitle: 'Dejar un mensaje / Crear ticket',
  ticketSubtitle: 'Déjanos tus datos y consulta; te responderemos en cuanto estemos en línea.',
  ticketNameLabel: 'Tu nombre',
  ticketNamePlaceholder: 'Ingresa tu nombre',
  ticketContactLabel: 'Correo o teléfono',
  ticketContactPlaceholder: 'nombre@ejemplo.com o teléfono',
  ticketSubjectLabel: 'Asunto',
  ticketSubjectPlaceholder: 'Resumen breve de tu consulta',
  ticketQuestionLabel: 'Consulta / Detalles',
  ticketQuestionPlaceholder: 'Describe cómo podemos ayudarte…',
  ticketSubmit: 'Enviar ticket',
  ticketSubmitting: 'Enviando…',
  ticketBackToChat: 'Volver al chat',
  ticketValidationRequired: 'Completa tu nombre, contacto y consulta.',
  ticketSubmitFailed: 'No se pudo enviar el ticket. Inténtalo de nuevo.',
  ticketSuccessTitle: 'Ticket enviado',
  ticketSuccessDesc: 'Hemos recibido tu mensaje y nos pondremos en contacto pronto.',
  ticketNoLabel: 'N.º de ticket',
  ticketSubmitAnother: 'Enviar otro',
};

const JA: WidgetStrings = {
  ...EN,
  defaultTitle: 'KeenChat サポート',
  defaultEmbeddedTitle: 'オンラインサポート',
  defaultSubtitle: '担当スタッフがオンライン中',
  placeholder: 'ご質問内容を入力してください...',
  searchPlaceholder: 'この会話のメッセージを検索',
  closeSearch: '検索を閉じる',
  backToList: '会話一覧へ戻る',
  back: '戻る',
  minimize: '最小化',
  close: '閉じる',
  typing: '担当者が入力中…',
  cancelQuote: '引用をキャンセル',
  voice: '音声',
  keyboard: 'キーボード',
  holdToTalk: '長押しして話す',
  send: '送信',
  moreAttachments: '画像・ファイル',
  emoji: '絵文字',
  image: '画像',
  camera: 'カメラ',
  file: 'ファイル',
  history: '履歴',
  swipeUpCancel: '上にスライドしてキャンセル',
  copy: 'コピー',
  quote: '引用返信',
  download: 'ダウンロード',
  langToggleLabel: 'JA',
  langToggleTitle: '言語を切り替え',
  uploadingAttachments: (count) => `${count} 件の添付ファイルを送信中…`,
  waitingNamed: (name) => `担当者「${name}」が接続しています…`,
  waitingGeneric: '有人オペレーターへ接続しています…',
  poweredByPrefix: '提供',
  today: '今日',
  yesterday: '昨日',
  formatDate: (date) => `${date.getFullYear()}年${date.getMonth() + 1}月${date.getDate()}日`,
  emojiPickerLabel: '絵文字を選択',
  emojiPopoverTitle: 'クイック絵文字',
  emojiClickHint: 'クリックで挿入',
  emojiFrequentLabel: 'よく使う絵文字',
  emojiCatSmileys: '顔文字',
  emojiCatMood: 'ビジネス',
  emojiCatGestures: 'ジェスチャー',
  emojiCatDaily: 'お祝い',
  statusConnecting: '接続中…',
  statusConnectFailed: '接続に失敗しました',
  statusOfflineDefault: '現在オフラインです。メッセージを残してください',
  statusReconnecting: '再接続中…',
  statusEnded: '終了済み',
  statusTransferring: '引き継ぎ中',
  statusOnline: 'オンライン',
  statusOffline: 'オフライン',
  guideTitleDefault: 'よくある質問',
  welcomeGreeting: (brand) => `${brand} へようこそ！`,
  welcomeFallback: '本日はどのようなご用件でしょうか？',
  loadingMessages: 'メッセージを読み込み中…',
  loadEarlierMessages: '以前のメッセージを読み込む',
  newMessagesDivider: 'ここから新着メッセージ',
  autoReplyBadge: '自動応答',
  messageRecalled: 'このメッセージは取り消されました',
  sending: '送信中…',
  sendFailed: '送信失敗',
  retry: '再試行',
  edited: '編集済み',
  pinned: 'ピン留め',
  forwarded: '転送メッセージ',
  aiBadgeTitle: 'AI 自動生成コンテンツ',
  aiNote: 'AI により生成（参考情報）',
  handoffToAgent: '有人サポートへ',
  tagImage: '[画像]',
  tagVoice: '[音声]',
  tagFile: '[ファイル]',
  tagMedia: '[メディア]',
  quoteReply: '引用返信',
  receiptUnread: '未読',
  receiptRead: '既読',
  receiptDelivered: '配信済み',
  meLabel: '自分',
  agentLabel: '担当者',
  viewOrder: '注文を見る',
  viewProduct: '商品を見る',
  imageFallback: '画像',
  loadFailedRetry: '読み込み失敗、クリックで再試行',
  voiceLabel: '音声',
  viewImage: '画像を表示',
  clickToZoom: 'クリックして拡大',
  quotePrefix: (label) => `${label} への返信`,
  searchHeading: 'チャット履歴を検索',
  searchHint: 'キーワードを入力して Enter で検索します。',
  searching: '検索中…',
  searchEmpty: (query) => `「${query}」に一致するメッセージはありません`,
  searchCount: (count) => `${count} 件のメッセージが見つかりました`,
  pinnedCount: (count) => `${count} 件のピン留め`,
  viewPinnedMessage: 'ピン留めメッセージを見る',
  ratingThanks: (score) => `${score} つ星の評価をありがとうございます`,
  ratingScoreTitle: (score) => `${score} 点`,
  ratingPrompt: '今回の対応で問題は解決しましたか？',
  conversationEnded: '会話が終了しました',
  restartConversation: '新しい会話を始める',
  micNotSupported: '音声録音は安全な HTTPS 接続下の対応ブラウザでご利用いただけます。',
  messageActions: 'メッセージ操作',
  uploadFailed: 'アップロードに失敗しました',
  networkUploadFailed: 'ネットワークエラーによりアップロードに失敗しました',
  uploadAborted: 'アップロードをキャンセルしました',
  networkErrorRetry: 'ネットワークエラーが発生しました。接続を確認して再試行してください。',
  requestFailed: 'リクエストに失敗しました',
  turnstileLoadFailed: 'セキュリティ検証の読み込みに失敗しました',
  turnstileNotReady: 'セキュリティ検証の準備ができていません。再試行してください。',
  turnstileTimeout: 'セキュリティ検証がタイムアウトしました。再試行してください。',
  turnstileIncomplete: 'セキュリティ検証が完了しませんでした。再試行してください。',
  turnstileExpired: 'セキュリティ検証の有効期限が切れました。再試行してください。',
  turnstileInitFailed: 'セキュリティ検証の初期化に失敗しました。再試行してください。',
  micAuthTimeout: 'マイクの許可が完了しませんでした。アクセスを許可するか対応ブラウザをご利用ください。',
  initFailed: '初期化に失敗しました',
  createConversationFailed: '会話の作成に失敗しました',
  createConversationFailedRetry: '会話の作成に失敗しました。再試行してください。',
  searchFailed: '検索に失敗しました',
  startConversationFirst: '会話を開始するには、まずメッセージを送信してください。',
  voiceMessageLabel: '音声メッセージ',
  voiceSendFailed: '音声メッセージの送信に失敗しました',
  offlineBarText: '現在オフラインまたは営業時間外です',
  offlineLeaveMessage: 'メッセージを残す',
  ticketTitle: 'お問い合わせ / チケット送信',
  ticketSubtitle: 'ご連絡先とお問い合わせ内容をご入力ください。担当者より折り返しご連絡いたします。',
  ticketNameLabel: 'お名前',
  ticketNamePlaceholder: 'お名前を入力してください',
  ticketContactLabel: 'メールアドレスまたは電話番号',
  ticketContactPlaceholder: 'name@example.com または電話番号',
  ticketSubjectLabel: '件名',
  ticketSubjectPlaceholder: 'お問い合わせの概要',
  ticketQuestionLabel: 'お問い合わせ内容',
  ticketQuestionPlaceholder: 'ご質問やご要望を詳しくご記入ください…',
  ticketSubmit: 'チケットを送信',
  ticketSubmitting: '送信中…',
  ticketBackToChat: 'チャットに戻る',
  ticketValidationRequired: 'お名前・ご連絡先・お問い合わせ内容を入力してください。',
  ticketSubmitFailed: '送信に失敗しました。時間をおいて再度お試しください。',
  ticketSuccessTitle: 'チケットを受け付けました',
  ticketSuccessDesc: 'メッセージを受け取りました。担当者より順次ご連絡いたします。',
  ticketNoLabel: 'チケット番号',
  ticketSubmitAnother: '続けて送信する',
};

const KO: WidgetStrings = {
  ...EN,
  defaultTitle: 'KeenChat 고객지원',
  defaultEmbeddedTitle: '실시간 상담',
  defaultSubtitle: '상담원 및 엔지니어 온라인',
  placeholder: '문의 내용을 입력해 주세요...',
  searchPlaceholder: '이 대화의 메시지 검색',
  closeSearch: '검색 닫기',
  backToList: '대화 목록으로 돌아가기',
  back: '뒤로',
  minimize: '최소화',
  close: '닫기',
  typing: '상담원이 입력 중…',
  cancelQuote: '답장 취소',
  voice: '음성',
  keyboard: '키보드',
  holdToTalk: '길게 눌러 말하기',
  send: '전송',
  moreAttachments: '이미지 및 파일',
  emoji: '이모지',
  image: '사진',
  camera: '카메라',
  file: '파일',
  history: '대화 기록',
  swipeUpCancel: '위로 밀어 취소',
  copy: '복사',
  quote: '답장',
  download: '다운로드',
  langToggleLabel: 'KO',
  langToggleTitle: '언어 변경',
  uploadingAttachments: (count) => `첨부 파일 ${count}개 전송 중…`,
  waitingNamed: (name) => `상담원 "${name}" 연결 중입니다…`,
  waitingGeneric: '상담원에게 연결 중입니다. 잠시만 기다려 주세요…',
  poweredByPrefix: '제공',
  today: '오늘',
  yesterday: '어제',
  formatDate: (date) => `${date.getFullYear()}년 ${date.getMonth() + 1}월 ${date.getDate()}일`,
  emojiPickerLabel: '이모지 선택',
  emojiPopoverTitle: '빠른 이모지',
  emojiClickHint: '클릭하여 삽입',
  emojiFrequentLabel: '자주 사용',
  emojiCatSmileys: '표정',
  emojiCatMood: '비즈니스',
  emojiCatGestures: '제스처',
  emojiCatDaily: '축하',
  statusConnecting: '연결 중…',
  statusConnectFailed: '연결 실패',
  statusOfflineDefault: '현재 오프라인입니다. 메시지를 남겨 주세요',
  statusReconnecting: '재연결 중…',
  statusEnded: '종료됨',
  statusTransferring: '연결 전환 중',
  statusOnline: '온라인',
  statusOffline: '오프라인',
  guideTitleDefault: '자주 묻는 질문',
  welcomeGreeting: (brand) => `${brand}에 오신 것을 환영합니다!`,
  welcomeFallback: '무엇을 도와드릴까요?',
  loadingMessages: '메시지 불러오는 중…',
  loadEarlierMessages: '이전 메시지 불러오기',
  newMessagesDivider: '새 메시지',
  autoReplyBadge: '자동 응답',
  messageRecalled: '메시지가 회수되었습니다',
  sending: '전송 중…',
  sendFailed: '전송 실패',
  retry: '재시도',
  edited: '수정됨',
  pinned: '고정됨',
  forwarded: '전달된 메시지',
  aiBadgeTitle: 'AI 자동 생성 응답',
  aiNote: 'AI 생성 응답(참고용)',
  handoffToAgent: '상담원 연결',
  tagImage: '[이미지]',
  tagVoice: '[음성]',
  tagFile: '[파일]',
  tagMedia: '[미디어]',
  quoteReply: '인용 답장',
  receiptUnread: '읽지 않음',
  receiptRead: '읽음',
  receiptDelivered: '전송됨',
  meLabel: '나',
  agentLabel: '상담원',
  viewOrder: '주문 보기',
  viewProduct: '상품 보기',
  imageFallback: '이미지',
  loadFailedRetry: '불러오기 실패, 클릭하여 재시도',
  voiceLabel: '음성',
  viewImage: '이미지 보기',
  clickToZoom: '클릭하여 확대',
  quotePrefix: (label) => `${label}에게 답장`,
  searchHeading: '대화 기록 검색',
  searchHint: '키워드를 입력하고 Enter를 눌러 검색하세요.',
  searching: '검색 중…',
  searchEmpty: (query) => `"${query}"에 해당하는 메시지가 없습니다`,
  searchCount: (count) => `${count}개의 메시지를 찾았습니다`,
  pinnedCount: (count) => `${count}개 고정됨`,
  viewPinnedMessage: '고정 메시지 보기',
  ratingThanks: (score) => `${score}점 평가해 주셔서 감사합니다`,
  ratingScoreTitle: (score) => `${score}점`,
  ratingPrompt: '이번 상담으로 문제가 해결되었나요?',
  conversationEnded: '대화가 종료되었습니다',
  restartConversation: '새 대화 시작',
  micNotSupported: '음성 녹음은 안전한 HTTPS 연결의 지원 브라우저에서 이용할 수 있습니다.',
  messageActions: '메시지 작업',
  uploadFailed: '업로드 실패',
  networkUploadFailed: '네트워크 오류로 업로드에 실패했습니다',
  uploadAborted: '업로드가 취소되었습니다',
  networkErrorRetry: '네트워크 오류입니다. 연결을 확인한 후 다시 시도해 주세요.',
  requestFailed: '요청 실패',
  turnstileLoadFailed: '보안 인증을 불러오지 못했습니다',
  turnstileNotReady: '보안 인증이 준비되지 않았습니다. 다시 시도해 주세요.',
  turnstileTimeout: '보안 인증 시간이 초과되었습니다. 다시 시도해 주세요.',
  turnstileIncomplete: '보안 인증이 완료되지 않았습니다. 다시 시도해 주세요.',
  turnstileExpired: '보안 인증이 만료되었습니다. 다시 시도해 주세요.',
  turnstileInitFailed: '보안 인증을 초기화하지 못했습니다. 다시 시도해 주세요.',
  micAuthTimeout: '마이크 권한 승인 시간이 초과되었습니다. 접근을 허용하거나 지원 브라우저를 사용해 주세요.',
  initFailed: '초기화 실패',
  createConversationFailed: '대화 생성 실패',
  createConversationFailedRetry: '대화 생성에 실패했습니다. 다시 시도해 주세요.',
  searchFailed: '검색 실패',
  startConversationFirst: '대화를 시작하려면 먼저 메시지를 보내 주세요.',
  voiceMessageLabel: '음성 메시지',
  voiceSendFailed: '음성 메시지 전송 실패',
  offlineBarText: '현재 오프라인이거나 운영 시간이 아닙니다',
  offlineLeaveMessage: '메시지 남기기',
  ticketTitle: '오프라인 문의 / 티켓 접수',
  ticketSubtitle: '연락처와 문의 내용을 남겨 주시면 상담원이 확인 후 빠르게 답변드리겠습니다.',
  ticketNameLabel: '이름',
  ticketNamePlaceholder: '성함 또는 닉네임을 입력해 주세요',
  ticketContactLabel: '이메일 또는 전화번호',
  ticketContactPlaceholder: 'name@example.com 또는 전화번호',
  ticketSubjectLabel: '제목',
  ticketSubjectPlaceholder: '문의 주제를 간단히 입력해 주세요',
  ticketQuestionLabel: '문의 내용',
  ticketQuestionPlaceholder: '궁금한 점이나 요청 사항을 자세히 작성해 주세요…',
  ticketSubmit: '티켓 제출',
  ticketSubmitting: '제출 중…',
  ticketBackToChat: '채팅으로 돌아가기',
  ticketValidationRequired: '이름, 연락처 및 문의 내용을 모두 입력해 주세요.',
  ticketSubmitFailed: '티켓 제출에 실패했습니다. 잠시 후 다시 시도해 주세요.',
  ticketSuccessTitle: '티켓이 접수되었습니다',
  ticketSuccessDesc: '문의가 정상적으로 접수되었습니다. 곧 연락드리겠습니다.',
  ticketNoLabel: '티켓 번호',
  ticketSubmitAnother: '추가 문의 남기기',
};

const PT: WidgetStrings = {
  ...EN,
  defaultTitle: 'Suporte KeenChat',
  defaultEmbeddedTitle: 'Atendimento ao Vivo',
  defaultSubtitle: 'Vendas e Engenharia Online',
  placeholder: 'Digite sua dúvida...',
  searchPlaceholder: 'Pesquisar mensagens neste chat',
  closeSearch: 'Fechar pesquisa',
  backToList: 'Voltar às conversas',
  back: 'Voltar',
  minimize: 'Minimizar',
  close: 'Fechar',
  typing: 'O agente está digitando…',
  cancelQuote: 'Cancelar resposta',
  voice: 'Voz',
  keyboard: 'Teclado',
  holdToTalk: 'Segure para falar',
  send: 'Enviar',
  moreAttachments: 'Imagens e arquivos',
  emoji: 'Emoji',
  image: 'Foto',
  camera: 'Câmera',
  file: 'Arquivo',
  history: 'Histórico',
  swipeUpCancel: 'Deslize para cima para cancelar',
  copy: 'Copiar',
  quote: 'Responder',
  download: 'Baixar',
  langToggleLabel: 'PT',
  langToggleTitle: 'Alterar idioma',
  uploadingAttachments: (count) => `Enviando ${count} anexo${count === 1 ? '' : 's'}…`,
  waitingNamed: (name) => `O agente "${name}" está entrando…`,
  waitingGeneric: 'Conectando você a um agente humano…',
  poweredByPrefix: 'Desenvolvido por',
  today: 'Hoje',
  yesterday: 'Ontem',
  formatDate: (date) =>
    date.toLocaleDateString('pt-BR', { year: 'numeric', month: 'short', day: 'numeric' }),
  emojiPickerLabel: 'Escolher emoji',
  emojiPopoverTitle: 'Reações rápidas',
  emojiClickHint: 'Clique para inserir',
  emojiFrequentLabel: 'Frequentes',
  emojiCatSmileys: 'Rostos',
  emojiCatMood: 'Negócios',
  emojiCatGestures: 'Gestos',
  emojiCatDaily: 'Celebração',
  statusConnecting: 'Conectando…',
  statusConnectFailed: 'Falha na conexão',
  statusOfflineDefault: 'Offline no momento, deixe uma mensagem',
  statusReconnecting: 'Reconectando…',
  statusEnded: 'Encerrado',
  statusTransferring: 'Transferindo',
  statusOnline: 'Online',
  statusOffline: 'Offline',
  guideTitleDefault: 'Perguntas frequentes',
  welcomeGreeting: (brand) => `Bem-vindo à ${brand}!`,
  welcomeFallback: 'Estamos prontos para ajudar. Como podemos auxiliar você hoje?',
  loadingMessages: 'Carregando mensagens…',
  loadEarlierMessages: 'Carregar mensagens anteriores',
  newMessagesDivider: 'Novas mensagens abaixo',
  autoReplyBadge: 'Resposta automática',
  messageRecalled: 'Esta mensagem foi removida',
  sending: 'Enviando…',
  sendFailed: 'Falha ao enviar',
  retry: 'Tentar novamente',
  edited: 'Editado',
  pinned: 'Fixado',
  forwarded: 'Encaminhada',
  aiBadgeTitle: 'Conteúdo gerado por IA',
  aiNote: 'Gerado por IA, apenas para referência',
  handoffToAgent: 'Falar com agente',
  tagImage: '[Imagem]',
  tagVoice: '[Voz]',
  tagFile: '[Arquivo]',
  tagMedia: '[Mídia]',
  quoteReply: 'Responder citação',
  receiptUnread: 'Não lida',
  receiptRead: 'Lida',
  receiptDelivered: 'Entregue',
  meLabel: 'Eu',
  agentLabel: 'Agente',
  viewOrder: 'Ver pedido',
  viewProduct: 'Ver produto',
  imageFallback: 'Imagem',
  loadFailedRetry: 'Falha ao carregar, clique para tentar novamente',
  voiceLabel: 'Voz',
  viewImage: 'Ver imagem',
  clickToZoom: 'Clique para ampliar',
  quotePrefix: (label) => `Respondendo a ${label}`,
  searchHeading: 'Pesquisar histórico',
  searchHint: 'Digite palavras-chave e pressione Enter para buscar.',
  searching: 'Pesquisando…',
  searchEmpty: (query) => `Nenhuma mensagem encontrada para "${query}"`,
  searchCount: (count) => `${count} mensage${count === 1 ? 'm' : 'ns'} encontrada${count === 1 ? '' : 's'}`,
  pinnedCount: (count) => `${count} fixada${count === 1 ? '' : 's'}`,
  viewPinnedMessage: 'Ver mensagem fixada',
  ratingThanks: (score) => `Obrigado pela avaliação de ${score} estrela${score === 1 ? '' : 's'}`,
  ratingScoreTitle: (score) => `${score} estrela${score === 1 ? '' : 's'}`,
  ratingPrompt: 'Esta conversa resolveu sua solicitação?',
  conversationEnded: 'Conversa encerrada',
  restartConversation: 'Iniciar novo chat',
  micNotSupported: 'A gravação de voz requer um navegador compatível em uma conexão HTTPS segura.',
  messageActions: 'Ações da mensagem',
  uploadFailed: 'Falha no envio',
  networkUploadFailed: 'Erro de rede, falha no envio',
  uploadAborted: 'Envio cancelado',
  networkErrorRetry: 'Erro de rede. Verifique sua conexão e tente novamente.',
  requestFailed: 'Falha na solicitação',
  turnstileLoadFailed: 'Falha ao carregar a verificação de segurança',
  turnstileNotReady: 'A verificação de segurança não está pronta. Tente novamente.',
  turnstileTimeout: 'A verificação de segurança expirou. Tente novamente.',
  turnstileIncomplete: 'A verificação de segurança não foi concluída. Tente novamente.',
  turnstileExpired: 'A verificação de segurança expirou. Tente novamente.',
  turnstileInitFailed: 'Não foi possível iniciar a verificação de segurança. Tente novamente.',
  micAuthTimeout: 'A autorização do microfone expirou. Permita o acesso ou use um navegador compatível.',
  initFailed: 'Falha na inicialização',
  createConversationFailed: 'Falha ao iniciar conversa',
  createConversationFailedRetry: 'Falha ao iniciar conversa. Tente novamente.',
  searchFailed: 'Falha na pesquisa',
  startConversationFirst: 'Envie uma mensagem primeiro para iniciar a conversa.',
  voiceMessageLabel: 'Mensagem de voz',
  voiceSendFailed: 'Falha ao enviar mensagem de voz',
  offlineBarText: 'Nossa equipe está offline no momento',
  offlineLeaveMessage: 'Deixar uma mensagem',
  ticketTitle: 'Deixar Mensagem / Abrir Ticket',
  ticketSubtitle: 'Informe seus dados e sua dúvida para que nossa equipe responda assim que possível.',
  ticketNameLabel: 'Seu nome',
  ticketNamePlaceholder: 'Digite seu nome',
  ticketContactLabel: 'E-mail ou telefone',
  ticketContactPlaceholder: 'nome@exemplo.com ou telefone',
  ticketSubjectLabel: 'Assunto',
  ticketSubjectPlaceholder: 'Resumo breve da sua solicitação',
  ticketQuestionLabel: 'Mensagem / Detalhes',
  ticketQuestionPlaceholder: 'Descreva como podemos ajudar você…',
  ticketSubmit: 'Enviar ticket',
  ticketSubmitting: 'Enviando…',
  ticketBackToChat: 'Voltar ao chat',
  ticketValidationRequired: 'Preencha seu nome, contato e mensagem.',
  ticketSubmitFailed: 'Falha ao enviar ticket. Tente novamente.',
  ticketSuccessTitle: 'Ticket enviado',
  ticketSuccessDesc: 'Recebemos sua mensagem e retornaremos em breve.',
  ticketNoLabel: 'N.º do ticket',
  ticketSubmitAnother: 'Enviar outro',
};

const DICT_MAP: Record<WidgetLang, WidgetStrings> = {
  en: EN,
  zh: ZH,
  es: ES,
  ja: JA,
  ko: KO,
  pt: PT,
};

/** 判断给定字符串是否为受支持的 6 语种代码。 */
export function isSupportedWidgetLang(raw?: string | null): raw is WidgetLang {
  return raw === 'en' || raw === 'zh' || raw === 'es' || raw === 'ja' || raw === 'ko' || raw === 'pt';
}

/** 将外部语言标签规范化为受支持的 6 语种代码，未匹配时回退至默认语种 `zh`。 */
export function normalizeLang(raw?: string): WidgetLang {
  const clean = (raw || '').trim().toLowerCase();
  if (clean.startsWith('en')) return 'en';
  if (clean.startsWith('zh')) return 'zh';
  if (clean.startsWith('es')) return 'es';
  if (clean.startsWith('ja')) return 'ja';
  if (clean.startsWith('ko')) return 'ko';
  if (clean.startsWith('pt')) return 'pt';
  return 'zh';
}

let activeWidgetLang: WidgetLang | null = null;

/** 记录当前活跃的访客端界面语言，供非 UI 模块（API / 录音 / 安全验证）获取对应提示文案。 */
export function setActiveWidgetLang(lang: WidgetLang): void {
  activeWidgetLang = lang;
}

/** 获取当前活跃的访客端界面语言，未显式设置时按页面或浏览器语言推断。 */
export function getActiveWidgetLang(): WidgetLang {
  if (activeWidgetLang) return activeWidgetLang;
  if (typeof document !== 'undefined' && document.documentElement?.lang) {
    return normalizeLang(document.documentElement.lang);
  }
  if (typeof navigator !== 'undefined' && navigator.language) {
    return normalizeLang(navigator.language);
  }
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
          setActiveWidgetLang(normalizedExplicit);
          return normalizedExplicit;
        }
      }
      const saved = window.sessionStorage.getItem(`${storagePrefix}.lang`);
      if (isSupportedWidgetLang(saved)) {
        setActiveWidgetLang(saved);
        return saved;
      }
    } catch {
      // ignore storage errors
    }
  }
  if (normalizedExplicit) {
    setActiveWidgetLang(normalizedExplicit);
    return normalizedExplicit;
  }
  if (typeof window !== 'undefined') {
    try {
      const urlLang = new URLSearchParams(window.location.search).get('lang');
      if (urlLang) {
        const resolved = normalizeLang(urlLang);
        setActiveWidgetLang(resolved);
        return resolved;
      }
    } catch {
      // ignore
    }
  }
  setActiveWidgetLang('zh');
  return 'zh';
}

/** 保存用户在当前会话内手动切换的语言偏好。 */
export function saveWidgetLang(storagePrefix: string, lang: WidgetLang): void {
  setActiveWidgetLang(lang);
  if (!storagePrefix || typeof window === 'undefined') return;
  try {
    window.sessionStorage.setItem(`${storagePrefix}.lang`, lang);
  } catch {
    // ignore
  }
}

/** 获取指定语种对应的完整访客端文案字典。 */
export function widgetStrings(lang: WidgetLang): WidgetStrings {
  return DICT_MAP[lang] ?? EN;
}
