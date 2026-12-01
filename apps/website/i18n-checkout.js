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
      plansHead: '<h2>Transparent Enterprise Plans — Zero Per-Seat Tax</h2><p>Start flexibly with monthly team billing, or lock in unlimited-seat annual Managed Cloud ($3,999/yr) and Private VPS ($9,999/yr) plans.</p>',
      footerBottom: '<span>KeenChat · Self-Hosted AI Live Chat &amp; Telegram Support</span><span>Multi-language ready: EN · 中文 · ES · JA</span>',
      starterTitle: 'Team Monthly Plan',
      starterDesc: 'Flexible monthly onboarding for growing teams',
      starterItems: ['Web, Shopify & WordPress live chat + AI KB', 'Telegram instant notifications & 2-way replies', 'Open API & fast team setup'],
      starterCta: 'Start ($399/mo)',
      growthTitle: 'Managed Cloud (Annual)',
      growthDesc: 'Unlimited seats (~$333.2/mo) · 24/7 AI + Telegram',
      growthItems: ['Unlimited agent seats · $0 per-seat tax', 'pgvector AI Knowledge Base & Agent Copilot', '2-Way Telegram live replies & up to 3 domains'],
      growthCta: 'Subscribe ($3,999/yr)',
      proTitle: 'Private VPS ($9,999/yr)',
      proDesc: 'Dedicated private server deployment · 100% data ownership',
      proItems: ['Dedicated Go + Flutter + Widget deployment', '100% White-Label · Unlimited seats & domains', 'Verified Visitor SSO, S3 archive & 1-on-1 ops'],
      proCta: 'Book Private VPS ($9,999/yr)',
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
      plansHead: '<h2>Planes Empresariales Transparentes Sin Impuesto por Agente</h2><p>Comienza con pago mensual flexible o elige nuestros planes anuales con agentes ilimitados: Cloud ($3,999/año) o VPS Privado ($9,999/año).</p>',
      footerBottom: '<span>KeenChat · Plataforma de Chat con IA y Telegram</span><span>Multilenguaje: EN · 中文 · ES · JA</span>',
      starterTitle: 'Plan Mensual de Equipo',
      starterDesc: 'Inicio flexible mes a mes para equipos en crecimiento',
      starterItems: ['Chat en vivo para Web, Shopify y WordPress + IA', 'Alertas instantáneas y respuestas en Telegram', 'API abierta y puesta en marcha rápida'],
      starterCta: 'Empezar ($399/mes)',
      growthTitle: 'Cloud Administrado (Anual)',
      growthDesc: 'Agentes ilimitados (~$333.2/mes) · IA 24/7 + Telegram',
      growthItems: ['Agentes ilimitados · $0 por asiento extra', 'Base de conocimientos IA + Copiloto', 'Respuestas bidireccionales en Telegram · hasta 3 dominios'],
      growthCta: 'Activar ($3,999/año)',
      proTitle: 'VPS Privado ($9,999/año)',
      proDesc: 'Despliegue en servidor propio · 100% soberanía de datos',
      proItems: ['Despliegue dedicado Go + Flutter + Widget', '100% Marca Blanca · Agentes y dominios ilimitados', 'SSO de visitantes, archivo S3 y soporte 1a1'],
      proCta: 'Solicitar VPS ($9,999/año)',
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
      plansHead: '<h2>席数課金なしの明快な法人料金プラン</h2><p>柔軟な月額チーム導入から、席数無制限のマネージドクラウド年額 ($3,999/年)・専用 VPS 導入 ($9,999/年) まで選択可能。</p>',
      footerBottom: '<span>KeenChat · AI チャット＆カスタマーサポート基盤</span><span>多言語対応: EN · 中文 · ES · JA</span>',
      starterTitle: 'チーム月額プラン',
      starterDesc: 'まずは月額から始めたい成長チーム向け',
      starterItems: ['Web / Shopify / WordPress チャット + AI ナレッジ', 'Telegram 即時通知＆双方向返信', 'オープン API と迅速な導入'],
      starterCta: '利用開始 ($399/月)',
      growthTitle: 'マネージドクラウド (年額)',
      growthDesc: '席数無制限 (月換算約 $333.2) · 24 時間 AI 応答',
      growthItems: ['オペレーター席数無制限・追加席課金ゼロ', 'AI ナレッジベース＆返信アシスタント', 'Telegram 双方向返信・最大 3 ドメイン対応'],
      growthCta: '今すぐ契約 ($3,999/年)',
      proTitle: 'プライベート VPS 導入 ($9,999/年)',
      proDesc: '自社専用サーバー環境・データ完全主権',
      proItems: ['Go + Flutter + Widget フル環境専有構築', '完全ホワイトラベル・席数＆ドメイン無制限', 'SSO 認証・S3 保管・専任エンジニア支援'],
      proCta: '専用導入を相談 ($9,999/年)',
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
        '<button class="btn btn-ghost" type="button" data-open="business" data-prefill="Inquire KeenChat Private VPS ($9,999/yr)">' + t.proCta + '</button></article>';
      return;
    }

    var plans = Array.isArray(cachedCatalog.plans) ? cachedCatalog.plans : [];
    var proUrl = cachedCatalog.proSourceUrl || '';
    var isZh = currentLang === 'zh';
    var d = DICT[currentLang] || DICT.en;
    var fmtPrice = function (raw) {
      var n = Number(raw);
      return Number.isFinite(n) ? n.toLocaleString('en-US', { maximumFractionDigits: 2 }) : String(raw || '');
    };
    var cards = plans.map(function (p) {
      var featured = p.plan === 'GROWTH' ? ' featured' : '';
      var btnCls = p.plan === 'GROWTH' ? 'btn btn-primary' : 'btn btn-ghost';
      var title = isZh ? p.titleZh : p.titleEn;
      var items = (isZh ? p.highlightsZh : p.highlightsEn) || [];
      var liHtml = items.map(function (it) { return '<li>' + it + '</li>'; }).join('');
      var isAnnual = String(p.billingCycle || '').toLowerCase() === 'annual';
      var priceText = fmtPrice(p.priceUsd);
      var unitZh = isAnnual ? '年' : '月';
      var unitEn = isAnnual ? 'yr' : 'mo';
      var ctaLabel = isZh
        ? '在线开通 — $' + priceText + '/' + unitZh
        : 'Subscribe — $' + priceText + '/' + unitEn;
      var consoleHref = '/console/?surface=agent&lang=' + (isZh ? 'zh' : 'en');
      return (
        '<article class="plan' + featured + '">' +
        '<h3>' + title + '</h3>' +
        '<p>$' + priceText + (isZh ? ' / ' + unitZh + '（支持多链免实名收银台自动开通）' : ' / ' + (isAnnual ? 'year' : 'month') + ' (USDC · USDT Checkout)') + '</p>' +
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

  var LANG_CODES = { zh: 'CN', en: 'US', es: 'ES', ja: 'JP' };
  var LANG_TRIGGER_LABELS = { zh: '简体中文', en: 'English', es: 'Español', ja: '日本語' };

  /** 返回对应语言的彩色圆形国旗 SVG 标记。 */
  function flagSvg(code) {
    if (code === 'zh') {
      return '<svg class="ks-lang-flag" viewBox="0 0 24 24" width="18" height="18" aria-hidden="true"><circle cx="12" cy="12" r="11" fill="#DE2910"/><polygon points="7.2,5.0 8.1,7.6 10.8,7.6 8.6,9.2 9.4,11.8 7.2,10.2 5.0,11.8 5.8,9.2 3.6,7.6 6.3,7.6" fill="#FFDE00"/><circle cx="13.2" cy="5.0" r="1.05" fill="#FFDE00"/><circle cx="15.1" cy="7.5" r="1.05" fill="#FFDE00"/><circle cx="14.7" cy="10.8" r="1.05" fill="#FFDE00"/><circle cx="12.4" cy="13.0" r="1.05" fill="#FFDE00"/></svg>';
    }
    if (code === 'es') {
      return '<svg class="ks-lang-flag" viewBox="0 0 24 24" width="18" height="18" aria-hidden="true"><defs><clipPath id="ks-es"><circle cx="12" cy="12" r="11"/></clipPath></defs><g clip-path="url(#ks-es)"><rect width="24" height="24" fill="#AA151B"/><rect y="6.5" width="24" height="11" fill="#F1BF00"/><circle cx="7.5" cy="12" r="2.2" fill="#AA151B"/></g></svg>';
    }
    if (code === 'ja') {
      return '<svg class="ks-lang-flag" viewBox="0 0 24 24" width="18" height="18" aria-hidden="true"><circle cx="12" cy="12" r="11" fill="#FFFFFF" stroke="#E2E8F0" stroke-width="1"/><circle cx="12" cy="12" r="5.2" fill="#BC002D"/></svg>';
    }
    return '<svg class="ks-lang-flag" viewBox="0 0 24 24" width="18" height="18" aria-hidden="true"><defs><clipPath id="ks-us"><circle cx="12" cy="12" r="11"/></clipPath></defs><g clip-path="url(#ks-us)"><rect width="24" height="24" fill="#FFFFFF"/><rect y="0" width="24" height="3.5" fill="#B22234"/><rect y="7" width="24" height="3.5" fill="#B22234"/><rect y="14" width="24" height="3.5" fill="#B22234"/><rect y="20.5" width="24" height="3.5" fill="#B22234"/><rect width="12.5" height="13.5" fill="#3C3B6E"/><circle cx="3.2" cy="3.2" r="0.9" fill="#fff"/><circle cx="6.3" cy="3.2" r="0.9" fill="#fff"/><circle cx="9.4" cy="3.2" r="0.9" fill="#fff"/><circle cx="4.7" cy="6.6" r="0.9" fill="#fff"/><circle cx="7.9" cy="6.6" r="0.9" fill="#fff"/><circle cx="3.2" cy="10" r="0.9" fill="#fff"/><circle cx="6.3" cy="10" r="0.9" fill="#fff"/><circle cx="9.4" cy="10" r="0.9" fill="#fff"/></g></svg>';
  }

  /**
   * 注入统一彩色国旗浮层语言切换器样式。
   */
  function ensureLangStyles() {
    if (document.getElementById('ks-lang-dd-style')) return;
    var st = document.createElement('style');
    st.id = 'ks-lang-dd-style';
    st.textContent =
      '.ks-lang-dd{position:relative;display:inline-block}' +
      '.ks-lang-trigger{list-style:none;display:inline-flex;align-items:center;gap:7px;height:36px;padding:0 12px 0 9px;border-radius:999px;background:#fff;border:1px solid #e2e7ff;color:#131b2e;font-size:13px;font-weight:600;cursor:pointer;user-select:none;box-shadow:0 2px 8px rgba(19,27,46,.05);transition:border-color .18s,box-shadow .18s,background .18s;white-space:nowrap}' +
      '.ks-lang-trigger::-webkit-details-marker{display:none}' +
      '.ks-lang-trigger:hover{border-color:#93b4fd;background:#faf8ff;box-shadow:0 4px 12px rgba(37,99,235,.10)}' +
      '.ks-lang-dd[open] .ks-lang-trigger{border-color:#2563eb;box-shadow:0 0 0 3px rgba(37,99,235,.12)}' +
      '.ks-lang-flag{flex-shrink:0;border-radius:999px;box-shadow:0 1px 2px rgba(19,27,46,.12)}' +
      '.ks-lang-chev{width:14px;height:14px;color:#64748b;transition:transform .2s;flex-shrink:0}' +
      '.ks-lang-dd[open] .ks-lang-chev{transform:rotate(180deg);color:#2563eb}' +
      '.ks-lang-menu{position:absolute;top:calc(100% + 8px);right:0;z-index:90;min-width:196px;padding:6px;border-radius:14px;background:#fff;border:1px solid #e2e7ff;box-shadow:0 14px 36px rgba(19,27,46,.12),0 2px 6px rgba(19,27,46,.04);display:flex;flex-direction:column;gap:2px}' +
      '.ks-lang-item{width:100%;border:none;background:transparent;cursor:pointer;text-align:left;display:flex;align-items:center;justify-content:space-between;gap:12px;padding:9px 12px;border-radius:10px;color:#131b2e;font-size:13.5px;font-weight:500;transition:background .15s,color .15s}' +
      '.ks-lang-item:hover{background:#f4f6ff}' +
      '.ks-lang-item.is-active{background:#eef2ff;color:#1d4ed8;font-weight:700}' +
      '.ks-lang-left{display:inline-flex;align-items:center;gap:8px}' +
      '.ks-lang-code{font-size:11px;font-weight:600;letter-spacing:.04em;color:#94a3b8}' +
      '.ks-lang-item.is-active .ks-lang-code{color:#3b82f6}' +
      '.ks-lang-check{width:15px;height:15px;color:#2563eb;flex-shrink:0;opacity:0}' +
      '.ks-lang-item.is-active .ks-lang-check{opacity:1}';
    document.head.appendChild(st);
  }

  /**
   * 挂载或同步 KeenChat 官网 4 语种彩色国旗语言切换器。
   */
  function ensureLangSelect() {
    ensureLangStyles();
    var dd = document.getElementById('site-lang-toggle');
    if (!dd) return null;
    if (dd.tagName !== 'DETAILS') {
      var next = document.createElement('details');
      next.id = 'site-lang-toggle';
      next.className = 'ks-lang-dd';
      next.setAttribute('data-lang-dd', '');
      next.innerHTML =
        '<summary class="ks-lang-trigger" aria-label="Select language">' +
        '<span class="ks-lang-flag-wrap">' + flagSvg(currentLang) + '</span>' +
        '<span class="ks-lang-current"></span>' +
        '<svg class="ks-lang-chev" viewBox="0 0 20 20" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M5.5 7.5 10 12l4.5-4.5"/></svg>' +
        '</summary>' +
        '<div class="ks-lang-menu" role="menu">' +
        SUPPORTED.map(function (code) {
          return '<button type="button" class="ks-lang-item" role="menuitemradio" data-lang-opt="' + code + '">' +
            '<span class="ks-lang-left">' + flagSvg(code) + '<span>' + LANG_LABELS[code] + '</span><span class="ks-lang-code">' + (LANG_CODES[code] || code.toUpperCase()) + '</span></span>' +
            '<svg class="ks-lang-check" viewBox="0 0 20 20" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M4.5 10.5 8.2 14.2 15.5 6.8"/></svg>' +
            '</button>';
        }).join('') +
        '</div>';
      dd.parentNode.replaceChild(next, dd);
      dd = next;
      dd.querySelectorAll('[data-lang-opt]').forEach(function (btn) {
        btn.addEventListener('click', function () {
          var chosen = btn.getAttribute('data-lang-opt');
          dd.removeAttribute('open');
          if (!chosen || chosen === currentLang) return;
          currentLang = chosen;
          try { window.localStorage.setItem(STORAGE_KEY, currentLang); } catch (_) {}
          applyLang();
        });
      });
      document.addEventListener('click', function (ev) {
        if (dd.hasAttribute('open') && !dd.contains(ev.target)) dd.removeAttribute('open');
      });
      document.addEventListener('keydown', function (ev) {
        if (ev.key === 'Escape') dd.removeAttribute('open');
      });
    }
    var flagWrap = dd.querySelector('.ks-lang-flag-wrap');
    if (flagWrap) flagWrap.innerHTML = flagSvg(currentLang);
    var curEl = dd.querySelector('.ks-lang-current');
    if (curEl) curEl.textContent = LANG_TRIGGER_LABELS[currentLang] || LANG_LABELS[currentLang] || 'English';
    dd.querySelectorAll('[data-lang-opt]').forEach(function (btn) {
      var active = btn.getAttribute('data-lang-opt') === currentLang;
      btn.classList.toggle('is-active', active);
      btn.setAttribute('aria-checked', active ? 'true' : 'false');
    });
    return dd;
  }

  function applyLang() {
    ensureLangSelect();

    if (currentLang === 'zh') {
      document.documentElement.lang = 'zh-CN';
      document.title = 'KeenChat AI 客服 · 智能接待与双向 Telegram 客服平台';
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
