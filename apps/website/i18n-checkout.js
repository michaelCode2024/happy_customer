(function () {
  'use strict';

  var STORAGE_KEY = 'tongyu.site.lang';
  var SUPPORTED = ['zh', 'en', 'es', 'ja'];
  var LANG_LABELS = {
    zh: '简体中文',
    en: 'English',
    es: 'Español',
    ja: '日本語',
  };
  var cachedCatalog = null;

  var DICT = {
    en: {
      htmlLang: 'en',
      docTitle: 'KeenChat · Self-Hosted AI Live Chat & 2-Way Telegram Support',
      brandHtml: '<img src="/website/logo.svg" width="36" height="36" alt=""><strong>KeenChat</strong><span>AI &amp; Telegram Support</span>',
      navLinks: '<a class="is-ai" href="#ai"><span class="spark" aria-hidden="true"></span>AI Reception</a><a href="#product">Features</a><a href="#integrate">Integrations</a><a href="#plans">Pricing</a><a href="/docs">API Docs</a><a href="/website/help.html" data-open="support">Support</a>',
      navDownloads: 'Downloads',
      navLogin: 'Sign In',
      navContact: 'Contact Sales',
      navConsole: 'Open Console',
      heroH1: 'AI Answers First.<br>Reply Anywhere via Telegram.',
      heroLead: 'KeenChat is a lightweight Go-powered AI live chat &amp; 2-way Telegram customer support platform. Grounded in your knowledge base, AI resolves repetitive questions 24/7 and hands complex chats seamlessly to your team.',
      heroActions: '<a class="btn btn-primary" href="#plans">View Cloud &amp; Self-Hosted Kit</a><button class="btn btn-ghost" type="button" data-open="business">Try Live AI Demo</button>',
      heroHint: '<span class="spark" aria-hidden="true"></span>Click the chat launcher in the bottom-right corner to test KeenChat AI live.',
      aiHead: '<h2>24/7 Knowledge-Grounded AI Reception</h2><p>Connect your FAQ and product docs once. KeenChat AI answers with streaming precision and hands off to humans when confidence drops below your threshold.</p>',
      flowHtml:
        '<li><span class="step">1</span><h3>Visitor Asks</h3><p>Web, Shopify, H5, and App inquiries enter AI reception first.</p></li>' +
        '<li><span class="step">2</span><h3>AI Searches Docs</h3><p>Streams accurate answers grounded strictly in your knowledge base.</p></li>' +
        '<li><span class="step">3</span><h3>Smart Handoff</h3><p>Transfers to human agents or Telegram instantly when unsure.</p></li>' +
        '<li><span class="step">4</span><h3>Gap Insights</h3><p>Unanswered questions are ranked automatically so you can add 1-click answers.</p></li>',
      productHead: '<h2>One Unified Workbench + Mobile Telegram Bridge</h2><p>Built in Go + Flutter for ultra-low memory footprint and instant notifications across Web, Android, iOS PWA, and Telegram.</p>',
      integrateHead: '<h2>1-Line Embed for Any Website, Shopify, or WordPress</h2><p>Paste a single lightweight Shadow-DOM script tag, or install our official WordPress &amp; WooCommerce plugin.</p>',
      plansHead: '<h2>Simple Cloud Plans &amp; Buy-Once Self-Hosted License</h2><p>Subscribe monthly or buy the full Docker + Go + Flutter self-hosted package once forever with zero recurring fees.</p>',
      footerBottom: '<span>KeenChat · Self-Hosted AI Live Chat &amp; Telegram Support</span><span>Multi-language ready: EN · 中文 · ES · JA</span>',
      starterTitle: 'Starter Plan',
      starterDesc: 'For solo founders & indie storefronts',
      starterItems: ['Web, Shopify & WordPress live chat', 'Telegram instant notifications', '3 seats · 15,000 msgs/mo'],
      starterCta: 'Start ($19/mo)',
      growthTitle: 'Growth AI Plan',
      growthDesc: '24/7 AI reception + 2-Way Telegram replies',
      growthItems: ['pgvector AI Knowledge Base & Copilot', '2-Way Telegram live replies & Forum Topics', '10 seats · 100,000 msgs/mo'],
      growthCta: 'Upgrade Now ($49/mo)',
      proTitle: 'Self-Hosted Pro Kit ($149)',
      proDesc: 'Buy once, self-host on Docker forever',
      proItems: ['Full Go + Flutter + Widget deployment kit', '100% White-Label · Unlimited seats', 'Zero monthly SaaS fees'],
      proCta: 'Buy Self-Hosted Pro ($149)',
    },
    es: {
      htmlLang: 'es',
      docTitle: 'KeenChat · Chat en Vivo con IA y Soporte Bidireccional en Telegram',
      brandHtml: '<img src="/website/logo.svg" width="36" height="36" alt=""><strong>KeenChat</strong><span>IA y Soporte en Telegram</span>',
      navLinks: '<a class="is-ai" href="#ai"><span class="spark" aria-hidden="true"></span>Recepción IA</a><a href="#product">Funciones</a><a href="#integrate">Integración</a><a href="#plans">Precios</a><a href="/docs">API</a><a href="/website/help.html" data-open="support">Soporte</a>',
      navDownloads: 'Descargas',
      navLogin: 'Iniciar sesión',
      navContact: 'Contacto',
      navConsole: 'Abrir Consola',
      heroH1: 'La IA Responde Primero.<br>Atiende desde Telegram.',
      heroLead: 'KeenChat es una plataforma ultraligera en Go de chat en vivo con IA y soporte bidireccional por Telegram. Responde 24/7 con tu base de conocimientos y transfiere casos complejos a tu equipo.',
      heroActions: '<a class="btn btn-primary" href="#plans">Ver Planes y Licencia Propia</a><button class="btn btn-ghost" type="button" data-open="business">Probar Demo IA</button>',
      heroHint: '<span class="spark" aria-hidden="true"></span>Haz clic en el botón inferior derecho para probar KeenChat IA en vivo.',
      aiHead: '<h2>Atención IA 24/7 Basada en tu Conocimiento</h2><p>Conecta tus preguntas frecuentes una sola vez. La IA responde en tiempo real y transfiere a un agente humano cuando hace falta.</p>',
      flowHtml:
        '<li><span class="step">1</span><h3>Consulta del Cliente</h3><p>Los mensajes de Web, H5 y App llegan primero a la IA.</p></li>' +
        '<li><span class="step">2</span><h3>Respuesta con Base Propia</h3><p>Genera respuestas precisas palabra por palabra según tu documentación.</p></li>' +
        '<li><span class="step">3</span><h3>Pase Automático a Humano</h3><p>Si la confianza es baja, transfiere al instante a tu consola o Telegram.</p></li>' +
        '<li><span class="step">4</span><h3>Mejora Continua</h3><p>Agrupa dudas no resueltas de los últimos 30 días para añadirlas en 1 clic.</p></li>',
      productHead: '<h2>Una Sola Consola + Puente Bidireccional con Telegram</h2><p>Desarrollado en Go + Flutter con consumo mínimo de RAM y alertas instantáneas en Web, Android, iOS y Telegram.</p>',
      integrateHead: '<h2>Integración en 1 Línea para Web, Shopify o WordPress</h2><p>Copia una etiqueta script ligera sin afectar la velocidad de tu tienda online.</p>',
      plansHead: '<h2>Planes Cloud y Licencia Self-Hosted de Pago Único</h2><p>Pago mensual flexible o compra única de código y paquete Docker sin cuotas mensuales.</p>',
      footerBottom: '<span>KeenChat · Plataforma de Chat con IA y Telegram</span><span>Multilenguaje: EN · 中文 · ES · JA</span>',
      starterTitle: 'Plan Inicial',
      starterDesc: 'Para tiendas independientes y emprendedores',
      starterItems: ['Chat en vivo para Web, Shopify y WordPress', 'Alertas instantáneas en Telegram', '3 agentes · 15,000 msj/mes'],
      starterCta: 'Empezar ($19/mes)',
      growthTitle: 'Plan Growth IA',
      growthDesc: 'Recepción IA 24/7 + Respuestas desde Telegram',
      growthItems: ['Base de conocimientos IA + Copiloto', 'Respuestas bidireccionales en Telegram', '10 agentes · 100,000 msj/mes'],
      growthCta: 'Activar ($49/mes)',
      proTitle: 'Licencia Self-Hosted Pro ($149)',
      proDesc: 'Pago único · Despliegue propio en Docker',
      proItems: ['Paquete completo Go + Flutter + Widget', '100% Marca Blanca · Agentes ilimitados', 'Cero cuotas mensuales'],
      proCta: 'Comprar Licencia ($149)',
    },
    ja: {
      htmlLang: 'ja',
      docTitle: 'KeenChat · 自社ホスト可能な AI チャット＆Telegram 双方向カスタマーサポート',
      brandHtml: '<img src="/website/logo.svg" width="36" height="36" alt=""><strong>KeenChat</strong><span>AI &amp; Telegram サポート</span>',
      navLinks: '<a class="is-ai" href="#ai"><span class="spark" aria-hidden="true"></span>AI 自動応答</a><a href="#product">機能一覧</a><a href="#integrate">導入方法</a><a href="#plans">料金プラン</a><a href="/docs">API 文書</a><a href="/website/help.html" data-open="support">サポート</a>',
      navDownloads: 'アプリ',
      navLogin: 'ログイン',
      navContact: 'お問い合わせ',
      navConsole: '管理画面へ',
      heroH1: 'まずは AI が即答。<br>複雑な相談は担当者へ。',
      heroLead: 'KeenChat は Go 製の超軽量 AI チャット＆Telegram 双方向サポート基盤です。ナレッジベースに基づき 24 時間自動応答し、判断が難しい質問はスムーズに有人対応へ引き継ぎます。',
      heroActions: '<a class="btn btn-primary" href="#plans">料金・買い切り版を見る</a><button class="btn btn-ghost" type="button" data-open="business">AI デモを試す</button>',
      heroHint: '<span class="spark" aria-hidden="true"></span>右下のチャットアイコンから今すぐ AI 応答を体験できます。',
      aiHead: '<h2>社内ナレッジに基づく 24 時間 AI 一次対応</h2><p>FAQ やドキュメントを登録するだけ。確信度が基準を下回る質問は自動で有人オペレーターや Telegram に転送します。</p>',
      flowHtml:
        '<li><span class="step">1</span><h3>お問い合わせ受信</h3><p>Web・EC・アプリの質問をまず AI が受け付けます。</p></li>' +
        '<li><span class="step">2</span><h3>ナレッジ検索・ストリーミング回答</h3><p>登録資料に基づき正確にリアルタイム回答します。</p></li>' +
        '<li><span class="step">3</span><h3>有人サポートへ自動転送</h3><p>難しい相談は同じワークベンチの担当者へ引き継ぎます。</p></li>' +
        '<li><span class="step">4</span><h3>未解決質問の自動集計</h3><p>過去 30 日間の未解決質問を頻度順に表示し、ワンクリックで追記。</p></li>',
      productHead: '<h2>統合ワークベンチ + モバイル＆Telegram 連携</h2><p>Go + Flutter 採用で低メモリ動作。Web・Android・iOS PWA で通知を逃しません。</p>',
      integrateHead: '<h2>タグ 1 行で Web サイト・Shopify・WordPress に導入</h2><p>軽量スクリプトを貼り付けるだけで、PC・スマホ・アプリすべてに対応します。</p>',
      plansHead: '<h2>クラウド月額プラン＆買い切りセルフホスト版</h2><p>手軽なクラウド利用はもちろん、自社サーバーで永久運用できる買い切りパッケージもご用意。</p>',
      footerBottom: '<span>KeenChat · AI チャット＆カスタマーサポート基盤</span><span>多言語対応: EN · 中文 · ES · JA</span>',
      starterTitle: 'スタータープラン',
      starterDesc: '個人開発・小規模 EC サイト向け',
      starterItems: ['Web / Shopify / WordPress チャット', 'Telegram 即時通知', '3 席 · 月 15,000 通まで'],
      starterCta: '利用開始 ($19/月)',
      growthTitle: 'Growth AI プラン',
      growthDesc: '24 時間 AI 応答 + Telegram 双方向返信',
      growthItems: ['AI ナレッジベース＆返信アシスタント', 'Telegram からの直接返信に対応', '10 席 · 月 100,000 通まで'],
      growthCta: '今すぐ開始 ($49/月)',
      proTitle: 'Self-Hosted 買い切り版 ($149)',
      proDesc: '一度の購入で自社 Docker 環境に永久導入',
      proItems: ['Go + Flutter + Widget フルセット', '完全ホワイトラベル · 席数無制限', '月額費用ゼロ'],
      proCta: '買い切り版を購入 ($149)',
    },
  };

  function detectInitialLang() {
    try {
      var q = new URLSearchParams(window.location.search).get('lang');
      if (SUPPORTED.indexOf(q) >= 0) return q;
      var saved = window.localStorage.getItem(STORAGE_KEY);
      if (SUPPORTED.indexOf(saved) >= 0) return saved;
    } catch (_) {}
    var nav = (navigator.language || '').toLowerCase();
    if (nav.indexOf('zh') === 0) return 'zh';
    if (nav.indexOf('es') === 0) return 'es';
    if (nav.indexOf('ja') === 0) return 'ja';
    if (nav.indexOf('en') === 0) return 'en';
    return 'zh';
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

  function setHtml(sel, translatedHtml) {
    var el = rememberZh(sel);
    if (!el) return;
    el.innerHTML = currentLang === 'zh' ? snapshots.get(sel) : translatedHtml;
  }

  function renderPlans() {
    var grid = rememberZh('.plan-grid');
    if (!grid) return;

    if (!cachedCatalog) {
      if (currentLang === 'zh') {
        grid.innerHTML = snapshots.get('.plan-grid');
        return;
      }
      var t = DICT[currentLang] || DICT.en;
      var mkList = function (arr) {
        return arr.map(function (x) { return '<li>' + x + '</li>'; }).join('');
      };
      grid.innerHTML =
        '<article class="plan"><h3>' + t.starterTitle + '</h3><p>' + t.starterDesc + '</p>' +
        '<ul>' + mkList(t.starterItems) + '</ul>' +
        '<a class="btn btn-ghost" href="/console/?surface=agent&lang=' + currentLang + '">' + t.starterCta + '</a></article>' +
        '<article class="plan featured"><h3>' + t.growthTitle + '</h3><p>' + t.growthDesc + '</p>' +
        '<ul>' + mkList(t.growthItems) + '</ul>' +
        '<a class="btn btn-primary" href="/console/?surface=agent&lang=' + currentLang + '">' + t.growthCta + '</a></article>' +
        '<article class="plan"><h3>' + t.proTitle + '</h3><p>' + t.proDesc + '</p>' +
        '<ul>' + mkList(t.proItems) + '</ul>' +
        '<button class="btn btn-ghost" type="button" data-open="business" data-prefill="Purchase KeenChat Self-Hosted Pro ($149)">' + t.proCta + '</button></article>';
      return;
    }

    var plans = Array.isArray(cachedCatalog.plans) ? cachedCatalog.plans : [];
    var proUrl = cachedCatalog.proSourceUrl || '';
    var isZh = currentLang === 'zh';
    var d = DICT[currentLang] || DICT.en;
    var cards = plans.map(function (p) {
      var featured = p.plan === 'GROWTH' ? ' featured' : '';
      var btnCls = p.plan === 'GROWTH' ? 'btn btn-primary' : 'btn btn-ghost';
      var title = isZh ? p.titleZh : p.titleEn;
      var items = (isZh ? p.highlightsZh : p.highlightsEn) || [];
      var liHtml = items.map(function (it) { return '<li>' + it + '</li>'; }).join('');
      var ctaLabel = isZh
        ? '在线开通 — $' + p.priceUsd + '/月'
        : 'Subscribe — $' + p.priceUsd + '/mo';
      var consoleHref = '/console/?surface=agent&lang=' + (isZh ? 'zh' : 'en');
      return (
        '<article class="plan' + featured + '">' +
        '<h3>' + title + '</h3>' +
        '<p>$' + p.priceUsd + (isZh ? ' / 月（支持多链免实名收银台自动开通）' : ' / month (USDC · USDT Checkout)') + '</p>' +
        '<ul>' + liHtml + '</ul>' +
        '<a class="' + btnCls + '" href="' + consoleHref + '">' + ctaLabel + '</a>' +
        '</article>'
      );
    });

    if (proUrl) {
      var sep = proUrl.indexOf('?') >= 0 ? '&' : '?';
      cards.push(
        '<article class="plan">' +
        '<h3>' + (isZh ? '私有化部署买断版' : d.proTitle) + '</h3>' +
        '<p>' + (isZh ? '一次买断源码 · 自有服务器永久部署' : d.proDesc) + '</p>' +
        '<ul>' +
        (isZh
          ? '<li>含完整 AI 知识库 + Telegram 双向秒回</li><li>100% 白标去版权 · 不限坐席数量</li><li>收银台付款后全自动秒发源码包</li>'
          : d.proItems.map(function (it) { return '<li>' + it + '</li>'; }).join('')) +
        '</ul>' +
        '<a class="btn btn-primary" href="' + proUrl + sep + 'lang=' + (isZh ? 'zh' : 'en') + '" target="_blank" rel="noopener noreferrer">' +
        (isZh ? '立即买断下载源码' : d.proCta) +
        '</a></article>'
      );
    }

    if (cards.length > 0) {
      grid.innerHTML = cards.join('');
    }
  }

  function ensureLangSelect() {
    var oldBtn = document.getElementById('site-lang-toggle');
    if (!oldBtn || oldBtn.tagName === 'SELECT') return oldBtn;
    var sel = document.createElement('select');
    sel.id = 'site-lang-toggle';
    sel.className = 'btn btn-outline btn-sm';
    sel.setAttribute('aria-label', 'Select language');
    sel.style.paddingInline = '12px';
    sel.style.cursor = 'pointer';
    SUPPORTED.forEach(function (code) {
      var opt = document.createElement('option');
      opt.value = code;
      opt.textContent = LANG_LABELS[code];
      sel.appendChild(opt);
    });
    oldBtn.parentNode.replaceChild(sel, oldBtn);
    sel.addEventListener('change', function () {
      currentLang = sel.value;
      try { window.localStorage.setItem(STORAGE_KEY, currentLang); } catch (_) {}
      applyLang();
    });
    return sel;
  }

  function applyLang() {
    var sel = ensureLangSelect();
    if (sel) sel.value = currentLang;

    if (currentLang === 'zh') {
      document.documentElement.lang = 'zh-CN';
      document.title = '通语 TongYu · AI 自动接待的企业客服平台';
    } else {
      var d = DICT[currentLang] || DICT.en;
      document.documentElement.lang = d.htmlLang;
      document.title = d.docTitle;
    }

    var t = DICT[currentLang] || DICT.en;
    setHtml('.site-header .brand', t.brandHtml);
    setHtml('.nav-links', t.navLinks);
    setHtml('[data-i18n="nav_downloads"]', t.navDownloads);
    setHtml('[data-i18n="nav_login"]', t.navLogin);
    setHtml('[data-i18n="nav_contact"]', t.navContact);
    setHtml('[data-i18n="nav_console"]', t.navConsole);

    setHtml('.hero-copy h1', t.heroH1);
    setHtml('.hero-copy .lead', t.heroLead);
    setHtml('.hero-actions', t.heroActions);
    setHtml('.hero-hint', t.heroHint);

    setHtml('#ai .section-head', t.aiHead);
    setHtml('#ai .flow', t.flowHtml);
    setHtml('#product .section-head', t.productHead);
    setHtml('#integrate .section-head', t.integrateHead);
    setHtml('#plans .section-head', t.plansHead);
    setHtml('.footer-bottom', t.footerBottom);

    var consoleLang = currentLang === 'zh' ? 'zh' : 'en';
    var links = document.querySelectorAll('a[href^="/console/"]');
    links.forEach(function (a) {
      var base = a.getAttribute('href').replace(/([?&])lang=[a-z]+/g, '').replace(/[?&]$/, '');
      a.setAttribute('href', base + (base.indexOf('?') >= 0 ? '&' : '?') + 'lang=' + consoleLang);
    });

    renderPlans();
  }

  document.addEventListener('DOMContentLoaded', function () {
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
