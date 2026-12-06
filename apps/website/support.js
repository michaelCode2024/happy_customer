(() => {
  'use strict';
  if (window.TongyuSupport) return;

  const CONFIG_URL = '/website/support-config.json';
  const WIDGET_URL = '/widget.js';
  const LOGO_URL = location.origin + '/website/logo.png?v=20261204f';
  const MASCOT_URL = location.origin + '/website/mascot-keenchat-anim.webp?v=20261204f';
  const POS_KEY = 'kc_mascot_pos_v2';
  const ENTRIES = ['business', 'support'];

  /**
   * 6 语种无障碍标签与聊天窗口文案映射。
   */
  const WIDGET_I18N = {
    en: {
      aria: 'Open AI Support Chat',
      title: 'KeenChat Support',
      subtitle: 'AI & Engineers Online',
      placeholder: 'Ask about setup, pricing, or deployment...',
      guest: 'Website Visitor',
      unavailable: 'Live chat is temporarily unavailable. Please try again later.',
      locale: 'en'
    },
    zh: {
      aria: '打开 AI 智能客服',
      title: 'KeenChat 在线支持',
      subtitle: 'AI 即时解答 · 可转人工顾问',
      placeholder: '请简述您的咨询或接入问题…',
      guest: '官网咨询访客',
      unavailable: '在线咨询暂时打不开，请稍后再试。',
      locale: 'zh-CN'
    },
    es: {
      aria: 'Abrir Chat de Soporte IA',
      title: 'Soporte KeenChat',
      subtitle: 'IA y Técnicos en Línea',
      placeholder: 'Consulta sobre planes o integración...',
      guest: 'Visitante Web',
      unavailable: 'El chat no está disponible en este momento.',
      locale: 'es'
    },
    ja: {
      aria: 'AI チャットサポートを開く',
      title: 'KeenChat サポート',
      subtitle: 'AI 即時回答 · 担当者へ接続可',
      placeholder: '導入や料金についてご質問ください…',
      guest: 'Web 訪問者',
      unavailable: '現在チャットを開けません。後ほどお試しください。',
      locale: 'ja'
    },
    ko: {
      aria: 'AI 지원 채팅 열기',
      title: 'KeenChat 고객지원',
      subtitle: 'AI 즉시 답변 · 담당자 연결 가능',
      placeholder: '도입 또는 연동 문의를 입력하세요…',
      guest: '웹 방문자',
      unavailable: '실시간 상담을 열 수 없습니다. 잠시 후 다시 시도해 주세요.',
      locale: 'ko'
    },
    pt: {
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
      avatarUrl: MASCOT_URL,
      launcher: 'none',
      source: 'WEB',
      locale: copy.locale,
      customCss:
        '@media (min-width: 481px){.rd-panel:not(.is-embedded){bottom:106px;height:min(620px,calc(100dvh - 126px))}}' +
        '.rd-header{gap:8px;padding:13px 14px}.rd-header-main{flex:1;min-width:0;gap:10px}.rd-header-main>.rd-avatar{width:38px;height:38px;border-radius:50%;background:rgba(255,255,255,0.95);border:1.5px solid rgba(255,255,255,0.6);overflow:hidden;padding:2px}.rd-empty .rd-avatar.lg{width:48px;height:48px;border-radius:14px;background:#F4F2FF;border:1px solid #E2E7FF;overflow:hidden;padding:2px}.rd-avatar.sm{background:#F4F2FF;border:1px solid #E2E7FF;overflow:hidden;padding:1px}.rd-brand-img{width:100%;height:100%;object-fit:contain;border-radius:inherit}',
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
      if (!prefill && typeof widget.toggle === 'function') {
        widget.toggle();
      } else {
        widget.open();
        if (prefill) widget.prefill(prefill);
      }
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
   * 同步更新右下角悬浮球的 6 语种无障碍标签。
   */
  function syncFabCopy() {
    const copy = getCopy();
    if (fabBtn) fabBtn.setAttribute('aria-label', copy.aria);
  }

  /**
   * 渲染右下角 3D 动态透明客服吉祥物（无气泡无圆点，支持全屏自由拖拽）。
   */
  function renderDock() {
    if (dock || !document.body.hasAttribute('data-tongyu-dock')) return;
    const copy = getCopy();
    dock = document.createElement('div');
    dock.className = 'ks-ai-fab-wrap';
    dock.innerHTML =
      `<button type="button" class="ks-ai-fab" data-open="support" aria-label="${copy.aria}">` +
      '<span class="ks-ai-fab-roam">' +
      '<span class="ks-ai-fab-aura" aria-hidden="true"></span>' +
      `<img class="ks-ai-fab-mascot" src="${MASCOT_URL}" alt="" width="82" height="86" draggable="false">` +
      '</span></button>';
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
    let lastX = 0;
    const pad = 10;

    const applyPos = (left, top) => {
      const rect = wrap.getBoundingClientRect();
      const w = rect.width || 84;
      const h = rect.height || 84;
      const maxX = Math.max(pad, window.innerWidth - w - pad);
      const maxY = Math.max(pad, window.innerHeight - h - pad);
      const x = Math.min(Math.max(pad, left), maxX);
      const y = Math.min(Math.max(pad, top), maxY);
      wrap.style.left = `${Math.round(x)}px`;
      wrap.style.top = `${Math.round(y)}px`;
      wrap.style.right = 'auto';
      wrap.style.bottom = 'auto';
      return { left: x, top: y };
    };

    try {
      const saved = JSON.parse(localStorage.getItem(POS_KEY) || 'null');
      if (saved && Number.isFinite(saved.left) && Number.isFinite(saved.top)) {
        requestAnimationFrame(() => applyPos(saved.left, saved.top));
      }
    } catch {}

    btn.addEventListener('pointerdown', (e) => {
      if (e.button !== 0 && e.pointerType === 'mouse') return;
      const rect = wrap.getBoundingClientRect();
      dragging = true;
      moved = false;
      startX = e.clientX;
      startY = e.clientY;
      lastX = e.clientX;
      origLeft = rect.left;
      origTop = rect.top;
      wrap.style.transition = 'none';
      btn.setPointerCapture?.(e.pointerId);
    });

    btn.addEventListener('pointermove', (e) => {
      if (!dragging) return;
      const dx = e.clientX - startX;
      const dy = e.clientY - startY;
      if (!moved && Math.hypot(dx, dy) < 6) return;
      moved = true;
      wrap.classList.add('is-dragging');
      const vx = e.clientX - lastX;
      lastX = e.clientX;
      const tilt = Math.max(-14, Math.min(14, vx * 1.1));
      wrap.style.setProperty('--ks-tilt', `${tilt.toFixed(1)}deg`);
      applyPos(origLeft + dx, origTop + dy);
    });

    const endDrag = (e) => {
      if (!dragging) return;
      dragging = false;
      wrap.classList.remove('is-dragging');
      wrap.style.setProperty('--ks-tilt', '0deg');
      try {
        if (btn.hasPointerCapture?.(e.pointerId)) btn.releasePointerCapture(e.pointerId);
      } catch {}
      if (!moved) return;
      const rect = wrap.getBoundingClientRect();
      let targetLeft = rect.left;
      const maxX = Math.max(pad, window.innerWidth - rect.width - pad);
      if (rect.left < 28) targetLeft = 12;
      else if (window.innerWidth - rect.right < 28) targetLeft = maxX;
      wrap.style.transition = 'left 0.22s ease-out, top 0.22s ease-out';
      const pos = applyPos(targetLeft, rect.top);
      try { localStorage.setItem(POS_KEY, JSON.stringify(pos)); } catch {}
      btn.dataset.skipClick = '1';
      setTimeout(() => { delete btn.dataset.skipClick; }, 140);
    };

    btn.addEventListener('pointerup', endDrag);
    btn.addEventListener('pointercancel', endDrag);
    window.addEventListener('resize', () => {
      if (wrap.style.left) {
        const rect = wrap.getBoundingClientRect();
        applyPos(rect.left, rect.top);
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

  /**
   * 读取并脱敏当前浏览器已登录坐席或租户标识，仅上报掩码后的匿名统计字段。
   * @returns {{uid: string, account: string}} 脱敏后的访客账户摘要
   */
  function resolvePulseIdentity() {
    const out = { uid: '', account: '' };
    try {
      const parseStoredJson = (key) => {
        const raw = localStorage.getItem(key);
        if (!raw) return null;
        let val = JSON.parse(raw);
        if (typeof val === 'string') val = JSON.parse(val);
        return val && typeof val === 'object' ? val : null;
      };
      const maskEmailOrId = (val) => {
        const s = String(val || '').trim();
        if (!s) return '';
        const at = s.indexOf('@');
        if (at > 0 && at < s.length - 1) {
          const local = s.slice(0, at);
          const domain = s.slice(at);
          if (local.length <= 1) return '*' + domain;
          if (local.length <= 3) return local.slice(0, 1) + '***' + domain;
          return local.slice(0, 3) + '***' + domain;
        }
        if (/^1[3-9]\d{9}$/.test(s)) {
          return s.slice(0, 3) + '****' + s.slice(7);
        }
        if (s.length <= 2) return s[0] + '*';
        if (s.length <= 5) return s[0] + '***' + s[s.length - 1];
        return s.slice(0, 2) + '***' + s.slice(-2);
      };
      const agent = parseStoredJson('flutter.tongyu.agent');
      const tenant = parseStoredJson('flutter.tongyu.tenant');
      const rawUid = (tenant && tenant.id) || (agent && agent.id) || '';
      const rawAcc = (agent && (agent.email || agent.displayName)) || (tenant && tenant.slug) || '';
      if (rawUid) out.uid = String(rawUid).trim().slice(0, 64);
      if (rawAcc) out.account = maskEmailOrId(rawAcc).slice(0, 64);
    } catch {}
    return out;
  }

  /**
   * 获取或生成跨标签页复用的访客会话标识（10–32 位）。
   * @returns {string} 会话标识
   */
  function resolvePulseSid() {
    let sid = '';
    try {
      sid = localStorage.getItem('ks_pulse_sid') || sessionStorage.getItem('ks_pulse_sid') || '';
      if (!sid || sid.length < 10 || sid.length > 32) {
        sid = (Math.random().toString(36).slice(2) + Date.now().toString(36)).slice(0, 16);
      }
      localStorage.setItem('ks_pulse_sid', sid);
      sessionStorage.setItem('ks_pulse_sid', sid);
    } catch {}
    return sid;
  }

  let pulseMaxScrollPct = 0;
  let pulseVisibleMs = 0;
  let pulseVisibleStart = document.visibilityState === 'hidden' ? 0 : Date.now();
  let pulseLeaveSent = false;

  /**
   * 刷新当前页面最大滚动百分比（0–100）。
   * @returns {number} 滚动深度百分比
   */
  function updateScrollDepth() {
    try {
      const doc = document.documentElement;
      const body = document.body;
      const scrollTop = window.scrollY || doc.scrollTop || (body && body.scrollTop) || 0;
      const winH = window.innerHeight || doc.clientHeight || 0;
      const totalH = Math.max(doc.scrollHeight || 0, (body && body.scrollHeight) || 0, 1);
      const pct = Math.min(100, Math.max(0, Math.round(((scrollTop + winH) / totalH) * 100)));
      if (pct > pulseMaxScrollPct) pulseMaxScrollPct = pct;
    } catch {}
    return pulseMaxScrollPct;
  }

  /**
   * 计算页面累计可见停留秒数。
   * @returns {number} 停留秒数
   */
  function currentDwellSec() {
    const activeMs = pulseVisibleStart > 0 ? Math.max(0, Date.now() - pulseVisibleStart) : 0;
    return Math.max(0, Math.round((pulseVisibleMs + activeMs) / 1000));
  }

  /**
   * 向 KitSpry Pulse 统一监控端上报 KeenChat 公开门户页的浏览、停留心跳、滚动深度与 CTA 点击事件。
   * 仅在非坐席后台路径（排除 /console 与 /agent）触发。
   *
   * @param {string} evName 事件类型
   * @param {string} label 目标文案
   * @param {string} target 目标链接或路径
   * @param {object} [meta] 可选附加业务元数据
   */
  function reportKeenchatPulse(evName, label, target, meta) {
    try {
      const p = location.pathname || '/';
      if (p.indexOf('/console') === 0 || p.indexOf('/agent') === 0) return;
      const sid = resolvePulseSid();
      const identity = resolvePulseIdentity();
      const qs = new URLSearchParams(location.search || '');
      const body = {
        site: location.hostname || 'chat.kitspry.com',
        path: p,
        event: evName,
        label: String(label || '').slice(0, 120),
        target: String(target || '').slice(0, 200),
        referer: document.referrer || '',
        from: (qs.get('from') || qs.get('ref') || '').trim(),
        utmSource: (qs.get('utm_source') || '').trim(),
        lang: activeLang(),
        sid,
        dwellSec: currentDwellSec(),
        scrollPct: updateScrollDepth(),
      };
      if (identity.uid) body.uid = identity.uid;
      if (identity.account) body.account = identity.account;
      if (meta && typeof meta === 'object') body.meta = meta;
      const payload = JSON.stringify(body);
      const url = 'https://kitspry.com/api/pulse/collect';
      if (navigator.sendBeacon) {
        navigator.sendBeacon(url, new Blob([payload], { type: 'text/plain;charset=UTF-8' }));
      } else {
        fetch(url, { method: 'POST', headers: { 'Content-Type': 'text/plain;charset=UTF-8' }, body: payload, keepalive: true, mode: 'cors' }).catch(() => {});
      }
    } catch {}
  }

  updateScrollDepth();
  reportKeenchatPulse('page_view', document.title, location.href);

  window.addEventListener('scroll', updateScrollDepth, { passive: true });
  document.addEventListener('visibilitychange', () => {
    if (document.visibilityState === 'hidden') {
      if (pulseVisibleStart > 0) {
        pulseVisibleMs += Math.max(0, Date.now() - pulseVisibleStart);
        pulseVisibleStart = 0;
      }
      if (!pulseLeaveSent) {
        pulseLeaveSent = true;
        reportKeenchatPulse('page_leave', document.title, location.href);
      }
    } else {
      pulseVisibleStart = Date.now();
      pulseLeaveSent = false;
    }
  });
  window.addEventListener('pagehide', () => {
    if (pulseVisibleStart > 0) {
      pulseVisibleMs += Math.max(0, Date.now() - pulseVisibleStart);
      pulseVisibleStart = 0;
    }
    if (!pulseLeaveSent) {
      pulseLeaveSent = true;
      reportKeenchatPulse('page_leave', document.title, location.href);
    }
  });
  setInterval(() => {
    if (document.visibilityState === 'visible') {
      reportKeenchatPulse('heartbeat', document.title, location.href);
    }
  }, 20000);

  document.addEventListener('click', (ev) => {
    const el = ev.target && ev.target.closest ? ev.target.closest('a,button,[data-open],[data-cta]') : null;
    if (!el) return;
    if (el.hasAttribute('data-open') && el.dataset.skipClick !== '1') {
      reportKeenchatPulse('consult_open', 'KeenChat Support Widget', '#consult');
      return;
    }
    const href = el.getAttribute('href') || '';
    const txt = (el.textContent || '').replace(/\s+/g, ' ').trim().slice(0, 80);
    if (/\.zip(\?|$)/i.test(href)) {
      reportKeenchatPulse('plugin_download', txt || href, href);
    } else if (/spaceiax\.com\/(pay\/|dashboard|docs)/i.test(href)) {
      reportKeenchatPulse('checkout_click', txt || href, href);
    } else if (
      el.hasAttribute('data-cta') ||
      el.classList.contains('entry-card') ||
      el.classList.contains('btn') ||
      el.classList.contains('button') ||
      /\/(console|downloads|docs|help)|#pricing|kitspry\.com/i.test(href)
    ) {
      const target = href || el.getAttribute('data-cta') || txt || '#cta';
      reportKeenchatPulse('cta_click', txt || target, target);
    }
  });
})();
