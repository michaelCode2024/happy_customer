(() => {
  'use strict';
  if (window.TongyuSupport) return;

  const CONFIG_URL = '/website/support-config.json';
  const WIDGET_URL = '/widget.js';
  const LOGO_URL = '/website/logo.png?v=20261204e';
  const MASCOT_URL = '/website/mascot-keenchat-anim.webp?v=20261204e';
  const POS_KEY = 'kc_fab_pos_v1';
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
   * 渲染右下角 3D 动态透明客服吉祥物并绑定全屏拖拽与边缘吸附。
   */
  function renderDock() {
    if (dock || !document.body.hasAttribute('data-tongyu-dock')) return;
    const copy = getCopy();
    dock = document.createElement('div');
    dock.className = 'ks-ai-fab-wrap';
    dock.innerHTML =
      `<span class="ks-ai-fab-tip">${copy.tip}</span>` +
      `<button type="button" class="ks-ai-fab" data-open="support" aria-label="${copy.aria}">` +
      `<img class="ks-ai-fab-mascot" src="${MASCOT_URL}" alt="" draggable="false">` +
      '<span class="ks-ai-fab-dot" aria-hidden="true"></span>' +
      '</button>';
    tipEl = dock.querySelector('.ks-ai-fab-tip');
    fabBtn = dock.querySelector('.ks-ai-fab');
    document.body.append(dock);
    bindDrag(dock, fabBtn);
  }

  function bindDrag(wrap, btn) {
    let dragging = false;
    let moved = false;
    let startX = 0;
    let startY = 0;
    let origLeft = 0;
    let origTop = 0;
    const pad = 12;

    const applyPos = (left, top, snap) => {
      const rect = wrap.getBoundingClientRect();
      const maxX = Math.max(pad, window.innerWidth - rect.width - pad);
      const maxY = Math.max(pad, window.innerHeight - rect.height - pad);
      const x = Math.min(Math.max(pad, left), maxX);
      const y = Math.min(Math.max(pad, top), maxY);
      wrap.classList.toggle('is-snapping', !!snap);
      wrap.classList.toggle('is-left', x + rect.width / 2 < window.innerWidth / 2);
      wrap.style.left = `${Math.round(x)}px`;
      wrap.style.top = `${Math.round(y)}px`;
      wrap.style.right = 'auto';
      wrap.style.bottom = 'auto';
      return { x, y };
    };

    try {
      const saved = JSON.parse(localStorage.getItem(POS_KEY) || 'null');
      if (saved && Number.isFinite(saved.x) && Number.isFinite(saved.y)) {
        requestAnimationFrame(() => applyPos(saved.x, saved.y, false));
      }
    } catch {}

    btn.addEventListener('pointerdown', (e) => {
      if (e.button !== 0 && e.pointerType === 'mouse') return;
      const rect = wrap.getBoundingClientRect();
      dragging = true;
      moved = false;
      startX = e.clientX;
      startY = e.clientY;
      origLeft = rect.left;
      origTop = rect.top;
      wrap.classList.remove('is-snapping');
      btn.setPointerCapture?.(e.pointerId);
    });

    window.addEventListener('pointermove', (e) => {
      if (!dragging) return;
      const dx = e.clientX - startX;
      const dy = e.clientY - startY;
      if (!moved && Math.hypot(dx, dy) < 6) return;
      moved = true;
      wrap.classList.add('is-dragging');
      applyPos(origLeft + dx, origTop + dy, false);
    });

    const endDrag = () => {
      if (!dragging) return;
      dragging = false;
      wrap.classList.remove('is-dragging');
      if (!moved) return;
      const rect = wrap.getBoundingClientRect();
      const snapLeft = rect.left + rect.width / 2 < window.innerWidth / 2 ? pad : window.innerWidth - rect.width - pad;
      const pos = applyPos(snapLeft, rect.top, true);
      try { localStorage.setItem(POS_KEY, JSON.stringify(pos)); } catch {}
      btn.dataset.skipClick = '1';
      setTimeout(() => { delete btn.dataset.skipClick; }, 80);
    };

    window.addEventListener('pointerup', endDrag);
    window.addEventListener('pointercancel', endDrag);
    window.addEventListener('resize', () => {
      if (wrap.style.left) {
        const rect = wrap.getBoundingClientRect();
        applyPos(rect.left, rect.top, false);
      }
    });
  }

  function warm(event) {
    if (warmed || !event.target.closest?.('[data-open]')) return;
    warmed = true;
    prepare().catch(() => {});
  }

  document.addEventListener('click', (event) => {
    const trigger = event.target.closest?.('[data-open]');
    if (!trigger || !ENTRIES.includes(trigger.dataset.open)) return;
    if (trigger.dataset.skipClick === '1') {
      event.preventDefault();
      return;
    }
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
