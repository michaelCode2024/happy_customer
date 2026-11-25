(function () {
  'use strict';

  var STORAGE_KEY = 'tongyu.site.lang';
  var cachedCatalog = null;

  function detectInitialLang() {
    try {
      var q = new URLSearchParams(window.location.search).get('lang');
      if (q === 'en' || q === 'zh') return q;
      var saved = window.localStorage.getItem(STORAGE_KEY);
      if (saved === 'en' || saved === 'zh') return saved;
    } catch (_) {}
    var nav = (navigator.language || '').toLowerCase();
    return nav.indexOf('zh') === 0 ? 'zh' : 'zh';
  }

  var currentLang = detectInitialLang();
  var snapshots = new Map();

  function rememberZh(sel) {
    var el = document.querySelector(sel);
    if (el && !snapshots.has(sel)) {
      snapshots.set(sel, el.innerHTML);
    }
    return el;
  }

  function setHtml(sel, enHtml) {
    var el = rememberZh(sel);
    if (!el) return;
    el.innerHTML = currentLang === 'en' ? enHtml : snapshots.get(sel);
  }

  function renderPlans() {
    var grid = rememberZh('.plan-grid');
    if (!grid) return;

    if (!cachedCatalog) {
      if (currentLang === 'en') {
        grid.innerHTML =
          '<article class="plan"><h3>Starter Plan</h3><p>For solo founders & indie storefronts</p>' +
          '<ul><li>Web, Shopify & WordPress live chat</li><li>Telegram instant notifications</li><li>3 seats · 15,000 msgs/mo</li></ul>' +
          '<a class="btn btn-ghost" href="/console/?surface=agent&lang=en">Start / Upgrade ($19/mo)</a></article>' +
          '<article class="plan featured"><h3>Growth AI Plan</h3><p>24/7 AI reception + 2-Way Telegram replies</p>' +
          '<ul><li>pgvector AI Knowledge Base & Copilot</li><li>2-Way Telegram live replies & Forum Topics</li><li>10 seats · 100,000 msgs/mo</li></ul>' +
          '<a class="btn btn-primary" href="/console/?surface=agent&lang=en">Upgrade Now ($49/mo)</a></article>' +
          '<article class="plan"><h3>Self-Hosted Pro Kit</h3><p>Buy once, self-host on Docker forever</p>' +
          '<ul><li>Full Go + Flutter + Widget source bundle</li><li>100% White-Label, unlimited seats</li><li>Zero monthly SaaS fees</li></ul>' +
          '<button class="btn btn-ghost" type="button" data-open="business" data-prefill="I would like to purchase the KeenChat Self-Hosted Pro license">Get Self-Hosted Pro</button></article>';
      } else {
        grid.innerHTML = snapshots.get('.plan-grid');
      }
      return;
    }

    var plans = Array.isArray(cachedCatalog.plans) ? cachedCatalog.plans : [];
    var proUrl = cachedCatalog.proSourceUrl || '';
    var isEn = currentLang === 'en';
    var cards = plans.map(function (p, idx) {
      var featured = p.plan === 'GROWTH' ? ' featured' : '';
      var btnCls = p.plan === 'GROWTH' ? 'btn btn-primary' : 'btn btn-ghost';
      var title = isEn ? p.titleEn : p.titleZh;
      var items = (isEn ? p.highlightsEn : p.highlightsZh) || [];
      var liHtml = items.map(function (it) { return '<li>' + it + '</li>'; }).join('');
      var ctaLabel = isEn
        ? 'Subscribe — $' + p.priceUsd + '/mo'
        : '在线开通 — $' + p.priceUsd + '/月';
      var consoleHref = '/console/?surface=agent&lang=' + currentLang;
      return (
        '<article class="plan' + featured + '">' +
        '<h3>' + title + '</h3>' +
        '<p>$' + p.priceUsd + (isEn ? ' / month (USDC · USDT Checkout)' : ' / 月（支持多链免实名收银台自动开通）') + '</p>' +
        '<ul>' + liHtml + '</ul>' +
        '<a class="' + btnCls + '" href="' + consoleHref + '">' + ctaLabel + '</a>' +
        '</article>'
      );
    });

    if (proUrl) {
      var sep = proUrl.indexOf('?') >= 0 ? '&' : '?';
      cards.push(
        '<article class="plan">' +
        '<h3>' + (isEn ? 'Self-Hosted Pro Source' : '私有化部署买断版') + '</h3>' +
        '<p>' + (isEn ? 'One-time purchase · Docker 5-min deploy' : '一次买断源码 · 自有服务器永久部署') + '</p>' +
        '<ul>' +
        '<li>' + (isEn ? 'Full AI RAG + 2-Way Telegram Bridge' : '含完整 AI 知识库 + Telegram 双向秒回') + '</li>' +
        '<li>' + (isEn ? '100% White-Label · Unlimited seats' : '100% 白标去版权 · 不限坐席数量') + '</li>' +
        '<li>' + (isEn ? 'Instant .zip auto-delivery after payment' : '收银台付款后全自动秒发源码包') + '</li>' +
        '</ul>' +
        '<a class="btn btn-primary" href="' + proUrl + sep + 'lang=' + currentLang + '" target="_blank" rel="noopener noreferrer">' +
        (isEn ? 'Buy Source Package' : '立即买断下载源码') +
        '</a></article>'
      );
    }

    if (cards.length > 0) {
      grid.innerHTML = cards.join('');
    }
  }

  function applyLang() {
    var isEn = currentLang === 'en';
    document.documentElement.lang = isEn ? 'en' : 'zh-CN';
    document.title = isEn
      ? 'KeenChat · AI Live Chat & 2-Way Telegram Customer Support'
      : '通语 TongYu · AI 自动接待的企业客服平台';

    var btn = document.getElementById('site-lang-toggle');
    if (btn) {
      btn.textContent = isEn ? '中文' : 'EN';
    }

    setHtml('.site-header .brand', '<img src="/website/logo.svg" width="36" height="36" alt=""><strong>KeenChat</strong><span>AI &amp; Telegram Support</span>');
    setHtml('.nav-links', '<a class="is-ai" href="#ai"><span class="spark" aria-hidden="true"></span>AI Reception</a><a href="#product">Features</a><a href="#integrate">Integrations</a><a href="#plans">Pricing</a><a href="/docs">API Docs</a><a href="/website/help.html" data-open="support">Support</a>');
    setHtml('[data-i18n="nav_downloads"]', 'Downloads');
    setHtml('[data-i18n="nav_login"]', 'Sign In');
    setHtml('[data-i18n="nav_contact"]', 'Contact Sales');
    setHtml('[data-i18n="nav_console"]', 'Open Console');

    setHtml('.hero-copy h1', 'AI Answers First.<br>Reply Anywhere via Telegram.');
    setHtml('.hero-copy .lead', 'KeenChat is a self-hostable AI live chat &amp; 2-way Telegram customer support platform. Grounded in your knowledge base, AI resolves repetitive questions 24/7 and hands complex chats seamlessly to your team on Web, Mobile, or Telegram.');
    setHtml('.hero-actions', '<a class="btn btn-primary" href="#plans">View Pricing &amp; Self-Hosted Kit</a><button class="btn btn-ghost" type="button" data-open="business">Try Live AI Demo</button>');
    setHtml('.hero-hint', '<span class="spark" aria-hidden="true"></span>Click the chat launcher in the bottom-right corner to test KeenChat AI live.');

    setHtml('#ai .section-head', '<h2>24/7 Knowledge-Grounded AI Reception</h2><p>Connect your FAQ and product docs once. KeenChat AI answers with streaming precision and hands off to humans or Telegram when confidence drops below your threshold.</p>');
    setHtml('#product .section-head', '<h2>One Unified Workbench + Mobile Telegram Bridge</h2><p>Web, Shopify, WordPress, H5, and App chats in one place — with built-in 2-way Telegram replies.</p>');
    setHtml('#integrate .section-head', '<h2>1-Line Embed for Any Website, Shopify, or WordPress</h2><p>Paste a single lightweight Shadow-DOM script tag, or install our official WordPress &amp; WooCommerce plugin.</p>');
    setHtml('#plans .section-head', '<h2>Simple Cloud Plans &amp; Buy-Once Self-Hosted License</h2><p>Upgrade instantly via our zero-KYC multi-chain checkout (USDC / USDT), or buy the self-hosted Docker edition once forever.</p>');
    setHtml('.footer-bottom', '<span>KeenChat · AI Live Chat &amp; Telegram Support Platform</span><span>Switch between 中文 and English anytime</span>');

    // Sync embedded console links with current language
    var links = document.querySelectorAll('a[href^="/console/"]');
    links.forEach(function (a) {
      var base = a.getAttribute('href').replace(/([?&])lang=(zh|en)/g, '').replace(/[?&]$/, '');
      a.setAttribute('href', base + (base.indexOf('?') >= 0 ? '&' : '?') + 'lang=' + currentLang);
    });

    renderPlans();
  }

  document.addEventListener('DOMContentLoaded', function () {
    var btn = document.getElementById('site-lang-toggle');
    if (btn) {
      btn.addEventListener('click', function () {
        currentLang = currentLang === 'en' ? 'zh' : 'en';
        try { window.localStorage.setItem(STORAGE_KEY, currentLang); } catch (_) {}
        applyLang();
      });
    }

    applyLang();

    fetch('/api/v1/checkout/plans')
      .then(function (r) { return r.ok ? r.json() : null; })
      .then(function (data) {
        if (data && Array.isArray(data.plans)) {
          cachedCatalog = data;
          renderPlans();
        }
      })
      .catch(function () {});
  });
})();
