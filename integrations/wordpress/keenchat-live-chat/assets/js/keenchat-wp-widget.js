(function () {
  'use strict';

  if (typeof window.KeenChatWP === 'undefined') return;
  var cfg = window.KeenChatWP;
  var STORAGE_KEY = 'keenchat_wp_session_v1';
  var LANG_KEY = 'keenchat_wp_lang_v1';
  var session = null;
  var lastId = 0;
  var pollTimer = null;
  var isOpen = false;

  var lang = cfg.defaultLang === 'zh' ? 'zh' : 'en';
  try {
    var savedLang = window.localStorage.getItem(LANG_KEY);
    if (savedLang === 'zh' || savedLang === 'en') lang = savedLang;
    var raw = window.localStorage.getItem(STORAGE_KEY);
    if (raw) session = JSON.parse(raw);
  } catch (_) {}

  var DICT = {
    en: {
      title: cfg.title || 'Live Support',
      subtitle: cfg.subtitle || 'We reply directly from Telegram',
      welcome: cfg.welcomeMessage || 'Hi there! How can we help you today?',
      placeholder: cfg.placeholder || 'Type a message…',
      send: 'Send',
      toggle: '中文',
      powered: '⚡ Powered by KeenChat'
    },
    zh: {
      title: cfg.title === 'Live Support' ? '在线客服' : (cfg.title || '在线客服'),
      subtitle: cfg.subtitle === 'We reply directly from Telegram' ? '客服将实时回复您的消息' : (cfg.subtitle || ''),
      welcome: cfg.welcomeMessage === 'Hi there! How can we help you today?' ? '您好！请问有什么可以帮您？' : (cfg.welcomeMessage || ''),
      placeholder: '请输入消息…',
      send: '发送',
      toggle: 'EN',
      powered: '⚡ 技术支持 KeenChat'
    }
  };

  var root = document.createElement('div');
  root.className = 'kcwp-root ' + (cfg.position === 'left' ? 'is-left' : 'is-right');
  root.style.setProperty('--kc-accent', cfg.primaryColor || '#3263FF');

  var panel = document.createElement('section');
  panel.className = 'kcwp-panel';
  panel.hidden = true;
  panel.setAttribute('role', 'dialog');

  var head = document.createElement('header');
  head.className = 'kcwp-head';
  var headInfo = document.createElement('div');
  var titleEl = document.createElement('strong');
  var subEl = document.createElement('small');
  headInfo.appendChild(titleEl);
  headInfo.appendChild(subEl);

  var actions = document.createElement('div');
  actions.className = 'kcwp-head-actions';
  var langBtn = document.createElement('button');
  langBtn.type = 'button';
  langBtn.className = 'kcwp-lang';
  var closeBtn = document.createElement('button');
  closeBtn.type = 'button';
  closeBtn.className = 'kcwp-close';
  closeBtn.textContent = '×';
  actions.appendChild(langBtn);
  actions.appendChild(closeBtn);

  head.appendChild(headInfo);
  head.appendChild(actions);

  var list = document.createElement('div');
  list.className = 'kcwp-messages';

  var welcomeEl = document.createElement('div');
  welcomeEl.className = 'kcwp-msg is-agent';
  list.appendChild(welcomeEl);

  var form = document.createElement('form');
  form.className = 'kcwp-form';
  var input = document.createElement('input');
  input.type = 'text';
  input.className = 'kcwp-input';
  input.maxLength = 2000;
  var sendBtn = document.createElement('button');
  sendBtn.type = 'submit';
  sendBtn.className = 'kcwp-send';
  form.appendChild(input);
  form.appendChild(sendBtn);

  panel.appendChild(head);
  panel.appendChild(list);
  panel.appendChild(form);

  var pwLink = null;
  if (cfg.showPoweredBy && cfg.poweredByUrl) {
    var pw = document.createElement('div');
    pw.className = 'kcwp-powered';
    pwLink = document.createElement('a');
    pwLink.href = cfg.poweredByUrl;
    pwLink.target = '_blank';
    pwLink.rel = 'noopener noreferrer';
    pw.appendChild(pwLink);
    panel.appendChild(pw);
  }

  var launcher = document.createElement('button');
  launcher.type = 'button';
  launcher.className = 'kcwp-launcher';
  launcher.innerHTML = '<svg viewBox="0 0 24 24"><path d="M21 15a2 2 0 0 1-2 2H7l-4 4V5a2 2 0 0 1 2-2h14a2 2 0 0 1 2 2z"></path></svg><span></span>';
  var launcherLabel = launcher.querySelector('span');

  function applyLang() {
    var d = DICT[lang];
    titleEl.textContent = d.title;
    subEl.textContent = d.subtitle;
    subEl.hidden = !d.subtitle;
    welcomeEl.textContent = d.welcome;
    welcomeEl.hidden = !d.welcome;
    input.placeholder = d.placeholder;
    sendBtn.textContent = d.send;
    langBtn.textContent = d.toggle;
    launcherLabel.textContent = d.title;
    if (pwLink) pwLink.textContent = d.powered;
  }
  applyLang();

  langBtn.addEventListener('click', function () {
    lang = lang === 'en' ? 'zh' : 'en';
    try { window.localStorage.setItem(LANG_KEY, lang); } catch (_) {}
    applyLang();
  });

  root.appendChild(panel);
  root.appendChild(launcher);
  document.body.appendChild(root);

  function ensureSession() {
    if (session && session.sessionId && session.token) {
      return Promise.resolve(session);
    }
    return fetch(cfg.restUrl + '/session', { method: 'POST' })
      .then(function (r) { return r.json(); })
      .then(function (data) {
        session = data;
        try { window.localStorage.setItem(STORAGE_KEY, JSON.stringify(session)); } catch (_) {}
        return session;
      });
  }

  function appendBubble(item) {
    var id = Number(item.id || 0);
    if (id && id <= lastId) return;
    if (id > lastId) lastId = id;

    var wrap = document.createElement('div');
    wrap.className = 'kcwp-msg ' + (item.senderType === 'VISITOR' ? 'is-visitor' : 'is-agent');
    if (item.senderType !== 'VISITOR' && item.senderName) {
      var s = document.createElement('div');
      s.className = 'kcwp-sender';
      s.textContent = item.senderName;
      wrap.appendChild(s);
    }
    var body = document.createElement('div');
    body.textContent = item.content || '';
    wrap.appendChild(body);
    list.appendChild(wrap);
    list.scrollTop = list.scrollHeight;
  }

  function pollMessages() {
    if (!session || !isOpen) return;
    var url = cfg.restUrl + '/messages?sessionId=' + encodeURIComponent(session.sessionId) +
      '&token=' + encodeURIComponent(session.token) + '&after=' + lastId;
    fetch(url)
      .then(function (r) { return r.ok ? r.json() : null; })
      .then(function (data) {
        if (!data || !Array.isArray(data.items)) return;
        data.items.forEach(appendBubble);
      })
      .catch(function () {});
  }

  function togglePanel(force) {
    isOpen = typeof force === 'boolean' ? force : !isOpen;
    panel.hidden = !isOpen;
    if (isOpen) {
      input.focus();
      ensureSession().then(function () {
        pollMessages();
        if (!pollTimer) pollTimer = window.setInterval(pollMessages, 3500);
      });
    } else if (pollTimer) {
      window.clearInterval(pollTimer);
      pollTimer = null;
    }
  }

  launcher.addEventListener('click', function () { togglePanel(); });
  closeBtn.addEventListener('click', function () { togglePanel(false); });

  form.addEventListener('submit', function (e) {
    e.preventDefault();
    var text = input.value.trim();
    if (!text) return;
    input.value = '';
    sendBtn.disabled = true;

    ensureSession()
      .then(function (s) {
        return fetch(cfg.restUrl + '/messages', {
          method: 'POST',
          headers: { 'Content-Type': 'application/json' },
          body: JSON.stringify({
            sessionId: s.sessionId,
            token: s.token,
            content: text,
            visitorName: cfg.visitorName || '',
            pageUrl: window.location.href,
            pageContext: cfg.pageContext || document.title
          })
        });
      })
      .then(function (r) { return r.ok ? r.json() : null; })
      .then(function (saved) {
        if (saved && saved.id) appendBubble(saved);
      })
      .finally(function () {
        sendBtn.disabled = false;
        input.focus();
      });
  });
})();
