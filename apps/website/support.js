(() => {
  'use strict';
  if (window.TongyuSupport) return;

  const CONFIG_URL = '/website/support-config.json';
  const WIDGET_URL = '/widget.js';
  const LOGO_URL = '/website/logo.svg?v=20261204b';
  const PANEL_CSS =
    '@media (min-width: 481px){.rd-panel:not(.is-embedded){bottom:20px;height:min(640px,calc(100dvh - 40px))}}';
  const ENTRIES = ['business', 'support'];

  /**
   * 6 语种悬浮球提示与聊天窗口文案映射。
   */
  const WIDGET_I18N = {
    en: {
      tip: 'AI Support Online',
      aria: 'Open AI Support Chat',
      title: 'KeenChat Support',
      subtitle: 'AI & Engineers Online',
      placeholder: 'Ask about setup, pricing, or deployment...',
      guest: 'Website Visitor',
      unavailable: 'Live chat is temporarily unavailable. Please try again later.',
      locale: 'en'
    },
    zh: {
      tip: 'AI 智能客服在线',
      aria: '打开 AI 智能客服',
      title: 'KeenChat 在线支持',
      subtitle: 'AI 即时解答 · 可转人工顾问',
      placeholder: '请简述您的咨询或接入问题…',
      guest: '官网咨询访客',
      unavailable: '在线咨询暂时打不开，请稍后再试。',
      locale: 'zh-CN'
    },
    es: {
      tip: 'Soporte IA en Línea',
      aria: 'Abrir Chat de Soporte IA',
      title: 'Soporte KeenChat',
      subtitle: 'IA y Técnicos en Línea',
      placeholder: 'Consulta sobre planes o integración...',
      guest: 'Visitante Web',
      unavailable: 'El chat no está disponible en este momento.',
      locale: 'es'
    },
    ja: {
      tip: 'AI サポート稼働中',
      aria: 'AI チャットサポートを開く',
      title: 'KeenChat サポート',
      subtitle: 'AI 即時回答 · 担当者へ接続可',
      placeholder: '導入や料金についてご質問ください…',
      guest: 'Web 訪問者',
      unavailable: '現在チャットを開けません。後ほどお試しください。',
      locale: 'ja'
    },
    ko: {
      tip: 'AI 고객지원 온라인',
      aria: 'AI 지원 채팅 열기',
      title: 'KeenChat 고객지원',
      subtitle: 'AI 즉시 답변 · 담당자 연결 가능',
      placeholder: '도입 또는 연동 문의를 입력하세요…',
      guest: '웹 방문자',
      unavailable: '실시간 상담을 열 수 없습니다. 잠시 후 다시 시도해 주세요.',
      locale: 'ko'
    },
    pt: {
      tip: 'Suporte IA Online',
      aria: 'Abrir Chat de Suporte IA',
      title: 'Suporte KeenChat',
      subtitle: 'IA e Especialistas Online',
      placeholder: 'Pergunte sobre implantação ou planos...',
      guest: 'Visitante do Site',
      unavailable: 'O chat está indisponível no momento.',
      locale: 'pt-BR'
    }
  };

  let loading;
  let warmed = false;
  let current;
  let opener;
  let dock;
  let tipEl;
  let fabBtn;
  let toastTimer;

  /**
   * 获取当前激活的 6 语种代码，默认为英文。
   * @returns {string} 语种代码
   */
  function activeLang() {
    if (window.TongyuSiteLang && typeof window.TongyuSiteLang.detectLang === 'function') {
      return window.TongyuSiteLang.detectLang();
    }
    const htmlLang = (document.documentElement.lang || '').toLowerCase();
    if (htmlLang.startsWith('zh')) return 'zh';
    if (htmlLang.startsWith('es')) return 'es';
    if (htmlLang.startsWith('ja')) return 'ja';
    if (htmlLang.startsWith('ko')) return 'ko';
    if (htmlLang.startsWith('pt')) return 'pt';
    return 'en';
  }

  /**
   * 读取当前语种对应的悬浮球与聊天窗词典。
   * @returns {object} 本地化词典对象
   */
  function getCopy() {
    return WIDGET_I18N[activeLang()] || WIDGET_I18N.en;
  }

  async function loadConfig() {
    const response = await fetch(CONFIG_URL, { cache: 'no-store' });
    if (!response.ok) throw new Error('config unavailable');
    return response.json();
  }

  function loadWidget() {
    if (window.TongYu) return Promise.resolve(window.TongYu);
    return new Promise((resolve, reject) => {
      const script = document.createElement('script');
      script.src = WIDGET_URL;
      script.async = true;
      script.onload = () =>
        window.TongYu
          ? resolve(window.TongYu)
          : reject(new Error('widget unavailable'));
      script.onerror = () => {
        script.remove();
        reject(new Error('widget unavailable'));
      };
      document.head.append(script);
    });
  }

  function prepare() {
    if (!loading) {
      loading = Promise.all([loadConfig(), loadWidget()]).catch((error) => {
        loading = undefined;
        throw error;
      });
    }
    return loading;
  }

  function entryOptions(settings, name) {
    const entries = settings.entries || {};
    const entry = entries[name] || {};
    const inboxKey = entry.inboxKey || entries.support?.inboxKey;
    if (!inboxKey) return undefined;
    const lang = activeLang();
    const copy = getCopy();
    const useZhConfig = lang === 'zh';
    const options = {
      endpoint: location.origin,
      inboxKey,
      title: useZhConfig ? (entry.title || copy.title) : copy.title,
      subtitle: useZhConfig ? (entry.subtitle || copy.subtitle) : copy.subtitle,
      placeholder: useZhConfig ? (entry.placeholder || copy.placeholder) : copy.placeholder,
      subject: entry.subject,
      displayName: copy.guest,
      referrer: location.origin + location.pathname,
      attributes: { supportSource: 'WEBSITE', supportEntry: name },
      logoUrl: LOGO_URL,
      avatarUrl: LOGO_URL,
      launcher: 'none',
      source: 'WEB',
      locale: copy.locale,
      customCss: PANEL_CSS,
      onEvent: handleEvent,
    };
    Object.keys(options).forEach((key) => {
      if (options[key] === undefined || options[key] === '') delete options[key];
    });
    return options;
  }

  /**
   * 唤起 KeenChat 在线咨询面板并可选预填消息。
   * @param {string} name 入口标识（business | support）
   * @param {string} [prefill] 预填至输入框的文本
   */
  async function open(name, prefill = '') {
    if (!ENTRIES.includes(name)) return;
    fabBtn?.setAttribute('aria-busy', 'true');
    try {
      const [settings, api] = await prepare();
      const options = settings.enabled ? entryOptions(settings, name) : undefined;
      if (!options) throw new Error('entry unavailable');
      let widget = api.widget;
      const lang = activeLang();
      if (!widget?.isConnected || current !== `${name}:${lang}`) {
        widget = api.mount(options);
        current = `${name}:${lang}`;
      }
      widget.open();
      if (prefill) widget.prefill(prefill);
    } catch {
      toast(getCopy().unavailable);
    } finally {
      fabBtn?.removeAttribute('aria-busy');
    }
  }

  function handleEvent(event) {
    if (event.type === 'open') {
      document.documentElement.classList.add('tongyu-chat-open');
      setBadge(0);
    } else if (event.type === 'close') {
      document.documentElement.classList.remove('tongyu-chat-open');
      if (opener?.isConnected) opener.focus();
    } else if (event.type === 'unread') {
      setBadge(Number(event.data?.count) || 0);
    }
  }

  function setBadge(count) {
    if (!fabBtn) return;
    fabBtn.querySelectorAll('.dock-badge').forEach((badge) => badge.remove());
    if (count <= 0) return;
    const badge = document.createElement('span');
    badge.className = 'dock-badge';
    badge.textContent = count > 99 ? '99+' : String(count);
    fabBtn.append(badge);
  }

  function toast(text) {
    let node = document.querySelector('.tongyu-toast');
    if (!node) {
      node = document.createElement('div');
      node.className = 'tongyu-toast';
      node.setAttribute('role', 'status');
      document.body.append(node);
    }
    node.textContent = text;
    clearTimeout(toastTimer);
    toastTimer = setTimeout(() => node.remove(), 4000);
  }

  /**
   * 同步更新右下角悬浮球的 6 语种提示文案与无障碍标签。
   */
  function syncFabCopy() {
    const copy = getCopy();
    if (tipEl) tipEl.textContent = copy.tip;
    if (fabBtn) fabBtn.setAttribute('aria-label', copy.aria);
  }

  /**
   * 渲染右下角 KitSpry 同款圆形 AI 机器人客服悬浮球。
   */
  function renderDock() {
    if (dock || !document.body.hasAttribute('data-tongyu-dock')) return;
    const copy = getCopy();
    dock = document.createElement('div');
    dock.className = 'ks-ai-fab-wrap';
    dock.innerHTML =
      `<span class="ks-ai-fab-tip">${copy.tip}</span>` +
      `<button type="button" class="ks-ai-fab" data-open="support" aria-label="${copy.aria}">` +
      '<svg class="ks-ai-fab-svg" viewBox="0 0 36 36" fill="none" aria-hidden="true">' +
      '<line x1="18" y1="4.5" x2="18" y2="9.5" stroke="#A5F3FC" stroke-width="2.2" stroke-linecap="round"/>' +
      '<circle cx="18" cy="4" r="2.2" fill="#67E8F9"/>' +
      '<rect x="6.5" y="9.5" width="23" height="17.5" rx="7.5" fill="#FFFFFF"/>' +
      '<rect x="3.5" y="15" width="3" height="7" rx="1.5" fill="#C4B5FD"/>' +
      '<rect x="29.5" y="15" width="3" height="7" rx="1.5" fill="#C4B5FD"/>' +
      '<rect x="10" y="13.2" width="16" height="9.2" rx="4.4" fill="#131B2E"/>' +
      '<circle cx="14.6" cy="17.8" r="2" fill="#38BDF8"/>' +
      '<circle cx="21.4" cy="17.8" r="2" fill="#38BDF8"/>' +
      '<circle cx="15.2" cy="17.2" r="0.65" fill="#FFFFFF"/>' +
      '<circle cx="22.0" cy="17.2" r="0.65" fill="#FFFFFF"/>' +
      '<path d="M14.8 24.1C15.9 25.1 20.1 25.1 21.2 24.1" stroke="#635BFF" stroke-width="1.8" stroke-linecap="round"/>' +
      '<path d="M13 29.2C14.8 30.8 21.2 30.8 23 29.2" stroke="#E0E7FF" stroke-width="2" stroke-linecap="round"/>' +
      '</svg>' +
      '<span class="ks-ai-fab-dot" aria-hidden="true"></span>' +
      '</button>';
    tipEl = dock.querySelector('.ks-ai-fab-tip');
    fabBtn = dock.querySelector('.ks-ai-fab');
    document.body.append(dock);
  }

  function warm(event) {
    if (warmed || !event.target.closest?.('[data-open]')) return;
    warmed = true;
    prepare().catch(() => {});
  }

  document.addEventListener('click', (event) => {
    const trigger = event.target.closest?.('[data-open]');
    if (!trigger || !ENTRIES.includes(trigger.dataset.open)) return;
    event.preventDefault();
    opener = trigger;
    void open(trigger.dataset.open, trigger.dataset.prefill || '');
  });
  document.addEventListener('pointerover', warm, { passive: true });
  document.addEventListener('focusin', warm);
  document.addEventListener('ks:langchange', syncFabCopy);

  window.TongyuSupport = { open };
  if (document.readyState === 'loading')
    document.addEventListener('DOMContentLoaded', renderDock, { once: true });
  else renderDock();
})();
