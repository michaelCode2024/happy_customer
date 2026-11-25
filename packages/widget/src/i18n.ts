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
}

const ZH: WidgetStrings = {
  defaultTitle: '通语客服',
  defaultEmbeddedTitle: '在线客服',
  defaultSubtitle: '通语为您服务',
  placeholder: '请输入消息…',
  searchPlaceholder: '搜索本会话的聊天记录',
  closeSearch: '关闭搜索',
  backToList: '返回会话列表',
  back: '返回',
  minimize: '最小化',
  close: '关闭',
  typing: '对方正在输入…',
  cancelQuote: '取消引用',
  voice: '语音',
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
  brandName: '通语',
};

const EN: WidgetStrings = {
  defaultTitle: 'KeenChat Support',
  defaultEmbeddedTitle: 'Live Support',
  defaultSubtitle: 'We typically reply in a few minutes',
  placeholder: 'Type a message…',
  searchPlaceholder: 'Search messages in this chat',
  closeSearch: 'Close search',
  backToList: 'Back to conversations',
  back: 'Back',
  minimize: 'Minimize',
  close: 'Close',
  typing: 'Agent is typing…',
  cancelQuote: 'Cancel reply',
  voice: 'Voice',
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
};

export function normalizeLang(raw?: string): WidgetLang {
  const clean = (raw || '').trim().toLowerCase();
  if (clean.startsWith('en')) return 'en';
  if (clean.startsWith('zh')) return 'zh';
  return 'zh';
}

export function loadSavedWidgetLang(storagePrefix: string, explicitLocale?: string): WidgetLang {
  if (storagePrefix && typeof window !== 'undefined') {
    try {
      const saved = window.localStorage.getItem(`${storagePrefix}.lang`);
      if (saved === 'en' || saved === 'zh') return saved;
    } catch {
      // ignore storage errors
    }
  }
  if (explicitLocale && explicitLocale.trim() !== '') {
    return normalizeLang(explicitLocale);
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

export function saveWidgetLang(storagePrefix: string, lang: WidgetLang): void {
  if (!storagePrefix || typeof window === 'undefined') return;
  try {
    window.localStorage.setItem(`${storagePrefix}.lang`, lang);
  } catch {
    // ignore
  }
}

export function widgetStrings(lang: WidgetLang): WidgetStrings {
  return lang === 'en' ? EN : ZH;
}
