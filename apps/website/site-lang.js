(function () {
  'use strict';

  var STORAGE_KEY = 'tongyu.site.lang';
  var LANGS = [
    { code: 'en', label: 'English', htmlLang: 'en' },
    { code: 'zh', label: '简体中文', htmlLang: 'zh-CN' },
    { code: 'es', label: 'Español', htmlLang: 'es' },
    { code: 'ja', label: '日本語', htmlLang: 'ja' },
    { code: 'ko', label: '한국어', htmlLang: 'ko' },
    { code: 'pt', label: 'Português', htmlLang: 'pt-BR' }
  ];
  var SUB_NAMES = {
    zh: { en: '英语', zh: '', es: '西班牙语', ja: '日语', ko: '韩语', pt: '葡萄牙语' },
    en: { en: '', zh: 'Chinese', es: 'Spanish', ja: 'Japanese', ko: 'Korean', pt: 'Portuguese' },
    es: { en: 'Inglés', zh: 'Chino', es: '', ja: 'Japonés', ko: 'Coreano', pt: 'Portugués' },
    ja: { en: '英語', zh: '中国語', es: 'スペイン語', ja: '', ko: '韓国語', pt: 'ポルトガル語' },
    ko: { en: '영어', zh: '중국어', es: '스페인어', ja: '일본어', ko: '', pt: '포르투갈어' },
    pt: { en: 'Inglês', zh: 'Chinês', es: 'Espanhol', ja: 'Japonês', ko: 'Coreano', pt: '' }
  };
  var FLAGS = {
    zh: '<svg class="ks-lang-flag" viewBox="0 0 24 18" aria-hidden="true"><rect width="24" height="18" rx="2.5" fill="#DE2910"/><g fill="#FFDE00"><polygon points="5.2,2.8 5.85,4.8 7.95,4.8 6.25,6.05 6.9,8.05 5.2,6.8 3.5,8.05 4.15,6.05 2.45,4.8 4.55,4.8"/><circle cx="9.6" cy="2.6" r="0.8"/><circle cx="11.1" cy="4.3" r="0.8"/><circle cx="11.1" cy="6.6" r="0.8"/><circle cx="9.6" cy="8.3" r="0.8"/></g></svg>',
    en: '<svg class="ks-lang-flag" viewBox="0 0 24 18" aria-hidden="true"><rect width="24" height="18" rx="2.5" fill="#FFFFFF"/><g fill="#B22234"><rect y="0" width="24" height="1.5"/><rect y="2.8" width="24" height="1.4"/><rect y="5.6" width="24" height="1.4"/><rect y="8.4" width="24" height="1.4"/><rect y="11.2" width="24" height="1.4"/><rect y="14.0" width="24" height="1.4"/><rect y="16.6" width="24" height="1.4"/></g><rect width="10.8" height="9.8" rx="1.2" fill="#3C3B6E"/><g fill="#FFFFFF"><circle cx="2.2" cy="2.1" r="0.65"/><circle cx="4.6" cy="2.1" r="0.65"/><circle cx="7.0" cy="2.1" r="0.65"/><circle cx="9.2" cy="2.1" r="0.65"/><circle cx="3.4" cy="4.0" r="0.65"/><circle cx="5.8" cy="4.0" r="0.65"/><circle cx="8.1" cy="4.0" r="0.65"/><circle cx="2.2" cy="5.9" r="0.65"/><circle cx="4.6" cy="5.9" r="0.65"/><circle cx="7.0" cy="5.9" r="0.65"/><circle cx="9.2" cy="5.9" r="0.65"/><circle cx="3.4" cy="7.8" r="0.65"/><circle cx="5.8" cy="7.8" r="0.65"/><circle cx="8.1" cy="7.8" r="0.65"/></g></svg>',
    es: '<svg class="ks-lang-flag" viewBox="0 0 24 18" aria-hidden="true"><rect width="24" height="18" rx="2.5" fill="#AA151B"/><rect y="4.5" width="24" height="9" fill="#F1BF00"/><rect x="5" y="7" width="3" height="4" rx="0.8" fill="#AA151B"/></svg>',
    ja: '<svg class="ks-lang-flag" viewBox="0 0 24 18" aria-hidden="true"><rect width="24" height="18" rx="2.5" fill="#FFFFFF"/><circle cx="12" cy="9" r="4.8" fill="#BC002D"/></svg>',
    ko: '<svg class="ks-lang-flag" viewBox="0 0 24 18" aria-hidden="true"><rect width="24" height="18" rx="2.5" fill="#FFFFFF"/><circle cx="12" cy="9" r="4.2" fill="#CD2E3A"/><path d="M7.8,9 A4.2,4.2 0 0,0 16.2,9 A2.1,2.1 0 0,0 12,9 A2.1,2.1 0 0,1 7.8,9 Z" fill="#0047A0"/><g stroke="#111827" stroke-width="1" stroke-linecap="round"><line x1="4" y1="3.8" x2="6.6" y2="5.4"/><line x1="3.3" y1="5.2" x2="5.9" y2="6.8"/><line x1="17.4" y1="5.4" x2="20" y2="3.8"/><line x1="18.1" y1="6.8" x2="20.7" y2="5.2"/><line x1="3.3" y1="12.8" x2="5.9" y2="11.2"/><line x1="4" y1="14.2" x2="6.6" y2="12.6"/><line x1="18.1" y1="11.2" x2="20.7" y2="12.8"/><line x1="17.4" y1="12.6" x2="20" y2="14.2"/></g></svg>',
    pt: '<svg class="ks-lang-flag" viewBox="0 0 24 18" aria-hidden="true"><rect width="24" height="18" rx="2.5" fill="#009C3B"/><polygon points="12,2.4 21.2,9 12,15.6 2.8,9" fill="#FFDF00"/><circle cx="12" cy="9" r="3.4" fill="#002776"/><path d="M8.9,8.4 Q12,7.2 15.1,9.5" fill="none" stroke="#FFFFFF" stroke-width="0.9"/></svg>'
  };

  /**
   * Normalizes an arbitrary language tag to one of the 6 supported codes.
   */
  function normalizeLang(raw) {
    var clean = String(raw || '').trim().toLowerCase();
    if (clean.indexOf('zh') === 0) return 'zh';
    if (clean.indexOf('es') === 0) return 'es';
    if (clean.indexOf('ja') === 0) return 'ja';
    if (clean.indexOf('ko') === 0) return 'ko';
    if (clean.indexOf('pt') === 0) return 'pt';
    if (clean.indexOf('en') === 0) return 'en';
    return '';
  }

  /**
   * Resolves the initial language from URL `?lang=`, localStorage, or browser locale.
   */
  function detectLang() {
    try {
      var q = normalizeLang(new URLSearchParams(window.location.search).get('lang'));
      if (q) return q;
      var saved = normalizeLang(window.localStorage.getItem(STORAGE_KEY));
      if (saved) return saved;
    } catch (_) {}
    return normalizeLang(navigator.language) || 'en';
  }

  /**
   * Injects shared CSS rules for the dual-label 6-language flag dropdown.
   */
  function injectStyles() {
    if (document.getElementById('ks-site-lang-style')) return;
    var st = document.createElement('style');
    st.id = 'ks-site-lang-style';
    st.textContent =
      '.ks-lang-dd{position:relative;display:inline-flex;align-items:center}' +
      '.ks-lang-trigger{list-style:none;outline:none;display:inline-flex;align-items:center;gap:8px;height:34px;padding:0 11px 0 9px;border-radius:999px;background:#fff;border:1px solid #e2e7ff;color:#131b2e;font-size:12.5px;font-weight:600;line-height:1;cursor:pointer;user-select:none;white-space:nowrap;box-shadow:0 2px 8px rgba(19,27,46,.05);transition:border-color .18s,box-shadow .18s,background-color .18s}' +
      '.ks-lang-trigger::-webkit-details-marker{display:none}' +
      '.ks-lang-trigger:hover{border-color:#a5b4fc;background:#faf8ff;box-shadow:0 4px 12px rgba(99,91,255,.10)}' +
      '.ks-lang-dd[open] .ks-lang-trigger,.ks-lang-trigger:focus-visible{border-color:#635bff;background:#fff;box-shadow:0 0 0 3px rgba(99,91,255,.14)}' +
      '.ks-lang-flag-wrap{display:inline-flex;align-items:center;flex-shrink:0}' +
      '.ks-lang-flag{width:20px;height:15px;border-radius:3px;flex-shrink:0;display:block;box-shadow:0 0 0 1px rgba(15,23,42,.12),0 1px 2px rgba(15,23,42,.08)}' +
      '.ks-lang-chev{width:13px;height:13px;color:#64748b;transition:transform .2s,color .2s;flex-shrink:0}' +
      '.ks-lang-dd[open] .ks-lang-chev{transform:rotate(180deg);color:#635bff}' +
      '.ks-lang-menu{position:absolute;top:calc(100% + 10px);right:0;z-index:90;min-width:240px;width:max-content;padding:6px;border-radius:14px;background:#fff;border:1px solid #e2e7ff;box-shadow:0 16px 40px -8px rgba(19,27,46,.14),0 4px 12px rgba(99,91,255,.06);display:flex;flex-direction:column;gap:4px}' +
      '.ks-lang-item{width:100%;border:none;background:transparent;cursor:pointer;text-align:left;text-decoration:none;display:flex;align-items:center;justify-content:space-between;gap:12px;min-height:38px;padding:8px 11px;border-radius:10px;color:#131b2e;font-size:13px;font-weight:500;line-height:1.25;white-space:nowrap;box-shadow:none;transform:none;outline:none;transition:background .15s,color .15s}' +
      '.ks-lang-item:hover{background:#f4f5ff;color:#131b2e;text-decoration:none;box-shadow:none}' +
      '.ks-lang-item.is-active,.ks-lang-item.is-active:hover{background:#eef0ff;color:#5347ee;font-weight:700}' +
      '.ks-lang-left{display:inline-flex;align-items:center;gap:9px;min-width:0;white-space:nowrap}' +
      '.ks-lang-sub{font-size:11.5px;font-weight:500;color:#94a3b8;white-space:nowrap}' +
      '.ks-lang-item.is-active .ks-lang-sub{color:#635bff}' +
      '.ks-lang-check{width:15px;height:15px;color:#635bff;flex-shrink:0;opacity:0}' +
      '.ks-lang-item.is-active .ks-lang-check{opacity:1}';
    document.head.appendChild(st);
  }

  /**
   * Appends or updates `?lang=<code>` on internal navigation links while preserving hashes.
   */
  function propagateLinks(lang) {
    document.querySelectorAll('a[href]').forEach(function (a) {
      var raw = a.getAttribute('href') || '';
      if (!raw || raw.charAt(0) === '#' || raw.indexOf('mailto:') === 0 || raw.indexOf('tel:') === 0) return;
      if (raw.indexOf('https://kitspry.com/') === 0) {
        var prefix = lang === 'en' ? '' : lang + '/';
        if (raw.indexOf('/keenchat') !== -1) {
          a.href = 'https://kitspry.com/' + prefix + 'keenchat/';
        } else {
          a.href = 'https://kitspry.com/' + prefix;
        }
        return;
      }
      if (raw.charAt(0) !== '/') return;
      if (raw.indexOf('/website/keenchat-live-chat.zip') === 0) return;
      try {
        var u = new URL(raw, window.location.origin);
        u.searchParams.set('lang', lang);
        a.href = u.pathname + u.search + u.hash;
      } catch (_) {}
    });
  }

  /**
   * Mounts the 6-language selector into `[data-site-lang-mount]` and binds page translation callbacks.
   */
  function initSiteLang(options) {
    injectStyles();
    var copyMap = (options && options.copy) || {};
    var onApply = options && options.onApply;
    var currentLang = detectLang();
    var mount = document.querySelector('[data-site-lang-mount]');
    var dd = null;
    var menu = null;
    var flagWrap = null;
    var curLbl = null;

    if (mount) {
      dd = document.createElement('details');
      dd.className = 'ks-lang-dd';
      dd.setAttribute('data-lang-dd', '');
      dd.innerHTML =
        '<summary class="ks-lang-trigger" aria-label="Switch language">' +
        '<span class="ks-lang-flag-wrap"></span>' +
        '<span class="ks-lang-cur"></span>' +
        '<svg class="ks-lang-chev" viewBox="0 0 20 20" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M5.5 7.5 10 12l4.5-4.5"/></svg>' +
        '</summary>' +
        '<div class="ks-lang-menu" role="menu"></div>';
      mount.replaceWith(dd);
      menu = dd.querySelector('.ks-lang-menu');
      flagWrap = dd.querySelector('.ks-lang-flag-wrap');
      curLbl = dd.querySelector('.ks-lang-cur');
    }

    function renderMenu(activeLang) {
      if (!menu) return;
      var subMap = SUB_NAMES[activeLang] || SUB_NAMES.en;
      menu.innerHTML = LANGS.map(function (item) {
        var active = item.code === activeLang;
        var sub = subMap[item.code] || '';
        var subHtml = sub ? '<span class="ks-lang-sub">' + sub + '</span>' : '';
        return (
          '<button type="button" class="ks-lang-item' + (active ? ' is-active' : '') + '" role="menuitemradio" aria-checked="' + (active ? 'true' : 'false') + '" data-lang-opt="' + item.code + '">' +
          '<span class="ks-lang-left">' + FLAGS[item.code] + '<span>' + item.label + '</span>' + subHtml + '</span>' +
          '<svg class="ks-lang-check" viewBox="0 0 20 20" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M4.5 10.5 8.2 14.2 15.5 6.8"/></svg>' +
          '</button>'
        );
      }).join('');
    }

    function apply(lang) {
      var meta = LANGS.find(function (item) { return item.code === lang; }) || LANGS[0];
      currentLang = meta.code;
      document.documentElement.lang = meta.htmlLang;
      if (flagWrap) flagWrap.innerHTML = FLAGS[meta.code];
      if (curLbl) curLbl.textContent = meta.label;
      renderMenu(meta.code);
      var dict = copyMap[meta.code] || copyMap.en;
      if (dict) {
        if (dict.docTitle) document.title = dict.docTitle;
        document.querySelectorAll('[data-i18n]').forEach(function (el) {
          var key = el.getAttribute('data-i18n');
          if (key && dict[key] != null) el.textContent = dict[key];
        });
        document.querySelectorAll('[data-i18n-html]').forEach(function (el) {
          var key = el.getAttribute('data-i18n-html');
          if (key && dict[key] != null) el.innerHTML = dict[key];
        });
        document.querySelectorAll('[data-i18n-prefill]').forEach(function (el) {
          var key = el.getAttribute('data-i18n-prefill');
          if (key && dict[key] != null) el.setAttribute('data-prefill', dict[key]);
        });
      }
      propagateLinks(meta.code);
      if (typeof onApply === 'function') onApply(meta.code, dict);
    }

    apply(currentLang);

    if (menu) {
      menu.addEventListener('click', function (ev) {
        var opt = ev.target && ev.target.closest ? ev.target.closest('[data-lang-opt]') : null;
        if (!opt) return;
        var nextLang = normalizeLang(opt.getAttribute('data-lang-opt'));
        if (dd) dd.removeAttribute('open');
        if (!nextLang || nextLang === currentLang) return;
        try { window.localStorage.setItem(STORAGE_KEY, nextLang); } catch (_) {}
        apply(nextLang);
      });
    }
    document.addEventListener('click', function (ev) {
      if (dd && dd.hasAttribute('open') && !dd.contains(ev.target)) dd.removeAttribute('open');
    });
    document.addEventListener('keydown', function (ev) {
      if (ev.key === 'Escape' && dd) dd.removeAttribute('open');
    });

    return {
      getLang: function () { return currentLang; },
      apply: apply
    };
  }

  window.TongyuSiteLang = {
    detectLang: detectLang,
    normalizeLang: normalizeLang,
    init: initSiteLang
  };
})();
