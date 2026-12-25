(function () {
  'use strict';

  var STORAGE_KEY = 'tongyu.site.lang';
  var SUPPORTED = ['en', 'zh', 'es', 'ja', 'ko', 'pt'];
  var LANG_LABELS = {
    en: 'English',
    zh: '简体中文',
    es: 'Español',
    ja: '日本語',
    ko: '한국어',
    pt: 'Português',
  };
  var cachedCatalog = null;

  /** 六语种对应的展示币种与对美元参考汇率表。 */
  var CURRENCY_BY_LANG = {
    en: { code: 'USD', symbol: '$', rate: 1.0, zeroDecimals: false },
    zh: { code: 'CNY', symbol: '¥', rate: 7.25, zeroDecimals: false },
    es: { code: 'EUR', symbol: '€', rate: 0.92, zeroDecimals: false },
    ja: { code: 'JPY', symbol: '¥', rate: 152.0, zeroDecimals: true },
    ko: { code: 'KRW', symbol: '₩', rate: 1400.0, zeroDecimals: true },
    pt: { code: 'BRL', symbol: 'R$', rate: 5.80, zeroDecimals: false },
  };

  /** 按当前语种将美元金额换算并格式化为本地货币字符串。 */
  function formatLocalPrice(usdAmount, lang) {
    var spec = CURRENCY_BY_LANG[lang] || CURRENCY_BY_LANG.en;
    var n = Number(usdAmount);
    if (!Number.isFinite(n)) return String(usdAmount || '');
    var converted = n * spec.rate;
    if (spec.code === 'USD') {
      return spec.symbol + Number(converted.toFixed(2)).toLocaleString('en-US', { maximumFractionDigits: 2 });
    }
    if (spec.zeroDecimals || Math.abs(converted) >= 100) {
      return spec.symbol + Math.round(converted).toLocaleString('en-US');
    }
    return spec.symbol + Number(converted.toFixed(2)).toLocaleString('en-US', { maximumFractionDigits: 2 });
  }

  /** 将美元/USDT 金额格式化为紧凑数字串。 */
  function formatUsdt(usdAmount) {
    var n = Number(usdAmount);
    return Number.isFinite(n) ? Number(n.toFixed(2)).toLocaleString('en-US', { maximumFractionDigits: 2 }) : String(usdAmount || '');
  }

  var DICT = {
    en: {
      htmlLang: 'en',
      docTitle: 'KeenChat · Self-Hosted AI Live Chat & 2-Way Telegram Support',
      brandHtml: '<img src="/website/logo.svg?v=20261204b" width="36" height="36" alt=""><strong>KeenChat</strong><span>AI &amp; Telegram Support</span>',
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
      plansHead: '<h2>Unlimited Agent Seats — Zero Per-Agent Fees</h2><p>Start flexibly with monthly cloud billing ($29/mo), or lock in unlimited-seat annual Managed Cloud ($299/yr) and Private VPS ($1,499/yr) plans.</p>',
      footerBottom: '<span>KeenChat · Self-Hosted AI Live Chat &amp; Telegram Support</span><span>Multi-language ready: EN · 中文 · ES · JA · KO · PT</span>',
      starterTitle: 'Cloud Monthly Plan',
      starterDesc: 'Flexible monthly onboarding for growing teams',
      starterItems: ['Web, Shopify & WordPress live chat + AI KB', 'Telegram instant notifications & 2-way replies', 'Open API & fast team setup'],
      starterCta: 'Start ($29/mo)',
      growthTitle: 'Managed Cloud (Annual)',
      growthDesc: 'Unlimited seats (~$24.9/mo) · 24/7 AI + Telegram',
      growthItems: ['Unlimited agent seats · $0 per-agent fee', 'AI Knowledge Base Auto-Reply & Agent Copilot', '2-Way Telegram live replies & up to 3 domains'],
      growthCta: 'Subscribe ($299/yr)',
      proTitle: 'Private VPS ($1,499/yr)',
      proDesc: 'Dedicated private server deployment · 100% data ownership',
      proItems: ['Dedicated Go + Flutter + Widget deployment', '100% White-Label · Unlimited seats & domains', 'Verified Visitor SSO, S3 archive & 1-on-1 ops'],
      proCta: 'Book Private VPS ($1,499/yr)',
    },
    es: {
      htmlLang: 'es',
      docTitle: 'KeenChat · Chat en Vivo con IA y Soporte Bidireccional en Telegram',
      brandHtml: '<img src="/website/logo.svg?v=20261204b" width="36" height="36" alt=""><strong>KeenChat</strong><span>IA y Soporte en Telegram</span>',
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
      plansHead: '<h2>Planes Empresariales Transparentes — Sin Cargo por Agente</h2><p>Comienza con pago mensual flexible (€27/mes) o elige nuestros planes anuales con agentes ilimitados: Cloud (€275/año) o VPS Privado (€1,379/año).</p>',
      footerBottom: '<span>KeenChat · Plataforma de Chat con IA y Telegram</span><span>Multilenguaje: EN · 中文 · ES · JA · KO · PT</span>',
      starterTitle: 'Plan Cloud Mensual',
      starterDesc: 'Inicio flexible mes a mes para equipos en crecimiento',
      starterItems: ['Chat en vivo para Web, Shopify y WordPress + IA', 'Alertas instantáneas y respuestas en Telegram', 'API abierta y puesta en marcha rápida'],
      starterCta: 'Empezar (€27/mes)',
      growthTitle: 'Cloud Administrado (Anual)',
      growthDesc: 'Agentes ilimitados (~€23/mes) · IA 24/7 + Telegram',
      growthItems: ['Agentes ilimitados · €0 por agente adicional', 'Base de conocimientos IA + Copiloto', 'Respuestas bidireccionales en Telegram · hasta 3 dominios'],
      growthCta: 'Activar (€275/año)',
      proTitle: 'VPS Privado (€1,379/año)',
      proDesc: 'Despliegue en servidor propio · 100% soberanía de datos',
      proItems: ['Despliegue dedicado Go + Flutter + Widget', '100% Marca Blanca · Agentes y dominios ilimitados', 'SSO de visitantes, archivo S3 y soporte 1a1'],
      proCta: 'Solicitar VPS (€1,379/año)',
    },
    ja: {
      htmlLang: 'ja',
      docTitle: 'KeenChat · 自社ホスト可能な AI チャット＆Telegram 双方向カスタマーサポート',
      brandHtml: '<img src="/website/logo.svg?v=20261204b" width="36" height="36" alt=""><strong>KeenChat</strong><span>AI &amp; Telegram サポート</span>',
      navLinks: '<a class="is-ai" href="#ai"><span class="spark" aria-hidden="true"></span>AI 自動応答</a><a href="#product">機能一覧</a><a href="#integrate">導入方法</a><a href="#plans">料金プラン</a><a href="/docs">API 文書</a><a href="/website/help.html" data-open="support">サポート</a>',
      navDownloads: 'アプリ',
      navLogin: 'ログイン',
      navContact: 'お問い合わせ',
      navConsole: '管理画面へ',
      heroH1: 'まずは AI が即答。<br>複雑な相談は担当者へ。',
      heroLead: 'KeenChat は Go 製の超軽量 AI チャット＆Telegram 双方向サポート基盤です。ナレッジベースに基づき 24 時間自動応答し、判断が難しい質問はスムーズに有人対応へ引き継ぎます。',
      heroActions: '<a class="btn btn-primary" href="#plans">料金プランを見る</a><button class="btn btn-ghost" type="button" data-open="business">AI デモを試す</button>',
      heroHint: '<span class="spark" aria-hidden="true"></span>右下のチャットアイコンから今すぐ AI 応答を体験できます。',
      aiHead: '<h2>社内ナレッジに基づく 24 時間 AI 一次対応</h2><p>FAQ やドキュメントを登録するだけ。確信度が基準を下回る質問は自動で有人オペレーターや Telegram に転送します。</p>',
      flowHtml:
        '<li><span class="step">1</span><h3>お問い合わせ受信</h3><p>Web・EC・アプリの質問をまず AI が受け付けます。</p></li>' +
        '<li><span class="step">2</span><h3>ナレッジ検索・ストリーミング回答</h3><p>登録資料に基づき正確にリアルタイム回答します。</p></li>' +
        '<li><span class="step">3</span><h3>有人サポートへ自動転送</h3><p>難しい相談は同じワークベンチの担当者へ引き継ぎます。</p></li>' +
        '<li><span class="step">4</span><h3>未解決質問の自動集計</h3><p>過去 30 日間の未解決質問を頻度順に表示し、ワンクリックで追記。</p></li>',
      productHead: '<h2>統合ワークベンチ + モバイル＆Telegram 連携</h2><p>Go + Flutter 採用で低メモリ動作。Web・Android・iOS PWA で通知を逃しません。</p>',
      integrateHead: '<h2>タグ 1 行で Web サイト・Shopify・WordPress に導入</h2><p>軽量スクリプトを貼り付けるだけで、PC・スマホ・アプリすべてに対応します。</p>',
      plansHead: '<h2>席数課金なしの明快な法人料金プラン</h2><p>柔軟な月額クラウドプラン (¥4,408/月) から、席数無制限のマネージドクラウド年額 (¥45,448/年)・専用 VPS 導入 (¥227,848/年) まで選択可能。</p>',
      footerBottom: '<span>KeenChat · AI チャット＆カスタマーサポート基盤</span><span>多言語対応: EN · 中文 · ES · JA · KO · PT</span>',
      starterTitle: 'クラウド月額プラン',
      starterDesc: 'まずは月額から始めたい成長チーム向け',
      starterItems: ['Web / Shopify / WordPress チャット + AI ナレッジ', 'Telegram 即時通知＆双方向返信', 'オープン API と迅速な導入'],
      starterCta: '利用開始 (¥4,408/月)',
      growthTitle: 'マネージドクラウド (年額)',
      growthDesc: '席数無制限 (月換算約 ¥3,787) · 24 時間 AI 応答',
      growthItems: ['オペレーター席数無制限・追加席課金ゼロ', 'AI ナレッジベース＆返信アシスタント', 'Telegram 双方向返信・最大 3 ドメイン対応'],
      growthCta: '今すぐ契約 (¥45,448/年)',
      proTitle: 'プライベート VPS 導入 (¥227,848/年)',
      proDesc: '自社専用サーバー環境・データ完全主権',
      proItems: ['Go + Flutter + Widget フル環境専有構築', '完全ホワイトラベル・席数＆ドメイン無制限', 'SSO 認証・S3 保管・専任エンジニア支援'],
      proCta: '専用導入を相談 (¥227,848/年)',
    },
    ko: {
      htmlLang: 'ko',
      docTitle: 'KeenChat · 자체 호스팅 AI 실시간 채팅 & Telegram 양방향 고객지원',
      brandHtml: '<img src="/website/logo.svg?v=20261204b" width="36" height="36" alt=""><strong>KeenChat</strong><span>AI &amp; Telegram 고객지원</span>',
      navLinks: '<a class="is-ai" href="#ai"><span class="spark" aria-hidden="true"></span>AI 응대</a><a href="#product">기능</a><a href="#integrate">연동</a><a href="#plans">요금제</a><a href="/docs">API 문서</a><a href="/website/help.html" data-open="support">지원</a>',
      navDownloads: '다운로드',
      navLogin: '로그인',
      navContact: '도입 문의',
      navConsole: '콘솔 열기',
      heroH1: 'AI가 먼저 즉답하고.<br>Telegram으로 어디서나 응대합니다.',
      heroLead: 'KeenChat은 초경량 Go 기반 AI 실시간 채팅 및 Telegram 양방향 고객지원 플랫폼입니다. 지식베이스를 바탕으로 24시간 자동 응답하고, 복잡한 문의는 상담원에게 즉시 인계합니다.',
      heroActions: '<a class="btn btn-primary" href="#plans">클라우드 &amp; 자체 구축 보기</a><button class="btn btn-ghost" type="button" data-open="business">AI 라이브 데모</button>',
      heroHint: '<span class="spark" aria-hidden="true"></span>우측 하단 채팅 버튼을 눌러 KeenChat AI를 바로 체험해 보세요.',
      aiHead: '<h2>지식베이스 기반 24시간 AI 1차 응대</h2><p>FAQ와 제품 문서를 한 번만 연결하세요. AI가 스트리밍으로 정확히 답변하고, 확신도가 낮으면 즉시 상담원이나 Telegram으로 넘깁니다.</p>',
      flowHtml:
        '<li><span class="step">1</span><h3>방문자 문의</h3><p>웹, Shopify, H5, 앱 문의가 먼저 AI 응대로 들어옵니다.</p></li>' +
        '<li><span class="step">2</span><h3>지식베이스 검색</h3><p>등록된 문서만을 근거로 정확한 답변을 실시간 생성합니다.</p></li>' +
        '<li><span class="step">3</span><h3>스마트 상담원 인계</h3><p>확신도가 낮으면 콘솔 또는 Telegram으로 즉시 전환합니다.</p></li>' +
        '<li><span class="step">4</span><h3>미해결 질문 인사이트</h3><p>답변하지 못한 질문을 자동 집계해 원클릭으로 지식에 추가합니다.</p></li>',
      productHead: '<h2>통합 워크벤치 + 모바일 Telegram 브리지</h2><p>Go + Flutter로 초저메모리 구동. 웹, Android, iOS PWA, Telegram에서 알림을 놓치지 않습니다.</p>',
      integrateHead: '<h2>웹사이트·Shopify·WordPress 한 줄 설치</h2><p>가벼운 Shadow-DOM 스크립트 한 줄만 붙여 넣거나 공식 WordPress 플러그인을 설치하세요.</p>',
      plansHead: '<h2>좌석당 추가 과금 없는 투명한 기업 요금제</h2><p>유연한 월간 클라우드 요금제(₩40,600/월)로 시작하거나 상담원 무제한 연간 매니지드 클라우드(₩418,600/년) 및 프라이빗 VPS(₩2,098,600/년)를 선택하세요.</p>',
      footerBottom: '<span>KeenChat · 자체 호스팅 AI 채팅 &amp; Telegram 고객지원</span><span>다국어 지원: EN · 中文 · ES · JA · KO · PT</span>',
      starterTitle: '클라우드 월간 플랜',
      starterDesc: '성장하는 팀을 위한 유연한 월간 구독',
      starterItems: ['웹·Shopify·WordPress 실시간 채팅 + AI 지식베이스', 'Telegram 즉시 알림 및 양방향 답장', '오픈 API 및 빠른 팀 온보딩'],
      starterCta: '시작하기 (₩40,600/월)',
      growthTitle: '매니지드 클라우드 (연간)',
      growthDesc: '상담원 무제한 (월 약 ₩34,883) · 24시간 AI + Telegram',
      growthItems: ['상담원 좌석 무제한 · 좌석당 과금 ₩0', 'AI 지식베이스 자동 응대 및 상담원 코파일럿', 'Telegram 양방향 실시간 응답 · 최대 3개 도메인'],
      growthCta: '구독하기 (₩418,600/년)',
      proTitle: '프라이빗 VPS (₩2,098,600/년)',
      proDesc: '전용 프라이빗 서버 구축 · 100% 데이터 주권',
      proItems: ['Go + Flutter + Widget 전용 서버 구축', '100% 화이트라벨 · 좌석 및 도메인 무제한', '방문자 SSO 인증, S3 아카이브 및 1:1 운영 지원'],
      proCta: '프라이빗 VPS 문의 (₩2,098,600/년)',
    },
    pt: {
      htmlLang: 'pt-BR',
      docTitle: 'KeenChat · Chat ao Vivo com IA e Suporte Bidirecional no Telegram',
      brandHtml: '<img src="/website/logo.svg?v=20261204b" width="36" height="36" alt=""><strong>KeenChat</strong><span>IA &amp; Suporte no Telegram</span>',
      navLinks: '<a class="is-ai" href="#ai"><span class="spark" aria-hidden="true"></span>Atendimento IA</a><a href="#product">Recursos</a><a href="#integrate">Integrações</a><a href="#plans">Planos</a><a href="/docs">Docs API</a><a href="/website/help.html" data-open="support">Suporte</a>',
      navDownloads: 'Downloads',
      navLogin: 'Entrar',
      navContact: 'Falar com Vendas',
      navConsole: 'Abrir Console',
      heroH1: 'A IA Responde Primeiro.<br>Atenda de Qualquer Lugar pelo Telegram.',
      heroLead: 'KeenChat é uma plataforma ultraleve em Go de chat ao vivo com IA e suporte bidirecional via Telegram. Baseada na sua base de conhecimento, a IA resolve dúvidas 24/7 e transfere casos complexos para sua equipe.',
      heroActions: '<a class="btn btn-primary" href="#plans">Ver Planos Cloud e VPS</a><button class="btn btn-ghost" type="button" data-open="business">Testar Demo IA</button>',
      heroHint: '<span class="spark" aria-hidden="true"></span>Clique no botão de chat no canto inferior direito para testar o KeenChat IA ao vivo.',
      aiHead: '<h2>Atendimento IA 24/7 Baseado no seu Conhecimento</h2><p>Conecte seu FAQ e manuais uma única vez. A IA responde em tempo real e transfere para um agente humano quando necessário.</p>',
      flowHtml:
        '<li><span class="step">1</span><h3>Visitante Pergunta</h3><p>Mensagens da Web, Shopify, H5 e App passam primeiro pela IA.</p></li>' +
        '<li><span class="step">2</span><h3>IA Consulta Documentos</h3><p>Gera respostas precisas em streaming estritamente com base na sua documentação.</p></li>' +
        '<li><span class="step">3</span><h3>Transferência Inteligente</h3><p>Passa instantaneamente para agentes humanos ou Telegram quando houver dúvida.</p></li>' +
        '<li><span class="step">4</span><h3>Insights de Lacunas</h3><p>Agrupa perguntas sem resposta para você adicionar soluções em 1 clique.</p></li>',
      productHead: '<h2>Console Unificado + Ponte Bidirecional no Telegram</h2><p>Construído em Go + Flutter para consumo mínimo de memória e notificações instantâneas na Web, Android, iOS PWA e Telegram.</p>',
      integrateHead: '<h2>Embed em 1 Linha para Qualquer Site, Shopify ou WordPress</h2><p>Cole uma única tag de script leve em Shadow-DOM ou instale nosso plugin oficial para WordPress e WooCommerce.</p>',
      plansHead: '<h2>Planos Empresariais Transparentes — Sem Cobrança por Agente</h2><p>Comece com assinatura mensal flexível (R$168/mês) ou garanta agentes ilimitados nos planos anuais Cloud (R$1,734/ano) e VPS Privado (R$8,694/ano).</p>',
      footerBottom: '<span>KeenChat · Chat ao Vivo com IA e Suporte no Telegram</span><span>Multilíngue: EN · 中文 · ES · JA · KO · PT</span>',
      starterTitle: 'Plano Cloud Mensal',
      starterDesc: 'Início mensal flexível para equipes em crescimento',
      starterItems: ['Chat ao vivo Web, Shopify e WordPress + IA', 'Alertas instantâneos e respostas no Telegram', 'API aberta e configuração rápida'],
      starterCta: 'Começar (R$168/mês)',
      growthTitle: 'Cloud Gerenciado (Anual)',
      growthDesc: 'Agentes ilimitados (~R$145/mês) · IA 24/7 + Telegram',
      growthItems: ['Agentes ilimitados · R$0 por agente adicional', 'Base de Conhecimento IA + Copiloto', 'Respostas bidirecionais no Telegram · até 3 domínios'],
      growthCta: 'Assinar (R$1,734/ano)',
      proTitle: 'VPS Privado (R$8,694/ano)',
      proDesc: 'Implantação em servidor próprio · 100% soberania de dados',
      proItems: ['Implantação dedicada Go + Flutter + Widget', '100% White-Label · Agentes e domínios ilimitados', 'SSO de visitantes, arquivo S3 e suporte 1 a 1'],
      proCta: 'Solicitar VPS (R$8,694/ano)',
    },
  };

  /** 解析初始页面语种（URL 参数 > 本地存储 > 浏览器语言）。 */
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
    if (nav.indexOf('ko') === 0) return 'ko';
    if (nav.indexOf('pt') === 0) return 'pt';
    if (nav.indexOf('en') === 0) return 'en';
    return 'en';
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
        '<button class="btn btn-ghost" type="button" data-open="business" data-prefill="Inquire KeenChat Private VPS ($1,499/yr)">' + t.proCta + '</button></article>';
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
      var isAnnual = String(p.billingCycle || '').toLowerCase() === 'annual';
      var localPrice = formatLocalPrice(p.priceUsd, currentLang);
      var usdtPrice = formatUsdt(p.priceUsd);
      var unitZh = isAnnual ? '年' : '月';
      var unitEn = isAnnual ? 'yr' : 'mo';
      var ctaLabel = isZh
        ? '在线开通 — ' + localPrice + '/' + unitZh
        : 'Subscribe — ' + localPrice + '/' + unitEn;
      var subLine = isZh
        ? localPrice + ' / ' + unitZh + '（≈ ' + usdtPrice + ' USDT/USDC 自动开通）'
        : (currentLang === 'en'
            ? localPrice + ' / ' + (isAnnual ? 'year' : 'month') + ' (USDC · USDT Checkout)'
            : localPrice + ' / ' + (isAnnual ? 'year' : 'month') + ' (≈ ' + usdtPrice + ' USDT/USDC)');
      var consoleHref = '/console/?surface=agent&lang=' + currentLang;
      return (
        '<article class="plan' + featured + '">' +
        '<h3>' + title + '</h3>' +
        '<p>' + subLine + '</p>' +
        '<ul>' + liHtml + '</ul>' +
        '<a class="' + btnCls + '" href="' + consoleHref + '">' + ctaLabel + '</a>' +
        '</article>'
      );
    });

    if (proUrl) {
      var sep = proUrl.indexOf('?') >= 0 ? '&' : '?';
      cards.push(
        '<article class="plan">' +
        '<h3>' + (isZh ? '私有化独立部署版' : d.proTitle) + '</h3>' +
        '<p>' + (isZh ? '商业源码授权 · 自有服务器独立部署' : d.proDesc) + '</p>' +
        '<ul>' +
        (isZh
          ? '<li>含完整 AI 知识库与 Telegram 双向即时回复</li><li>100% 白标去版权 · 不限坐席数量</li><li>支付确认后自动交付部署包</li>'
          : d.proItems.map(function (it) { return '<li>' + it + '</li>'; }).join('')) +
        '</ul>' +
        '<a class="btn btn-primary" href="' + proUrl + sep + 'lang=' + currentLang + '" target="_blank" rel="noopener noreferrer">' +
        (isZh ? '获取私有化部署授权' : d.proCta) +
        '</a></article>'
      );
    }

    if (cards.length > 0) {
      grid.innerHTML = cards.join('');
    }
  }

  var LANG_CODES = { en: 'EN', zh: 'ZH', es: 'ES', ja: 'JA', ko: 'KO', pt: 'PT' };
  var LANG_TRIGGER_LABELS = {
    en: 'English',
    zh: '简体中文',
    es: 'Español',
    ja: '日本語',
    ko: '한국어',
    pt: 'Português',
  };

  /** 返回对应语言的 24x18 彩色国旗 SVG 标记（无 clipPath ID 冲突）。 */
  function flagSvg(code) {
    if (code === 'zh') {
      return '<svg class="ks-lang-flag" viewBox="0 0 24 18" aria-hidden="true"><rect width="24" height="18" rx="2.5" fill="#DE2910"/><g fill="#FFDE00"><polygon points="5.2,2.8 5.85,4.8 7.95,4.8 6.25,6.05 6.9,8.05 5.2,6.8 3.5,8.05 4.15,6.05 2.45,4.8 4.55,4.8"/><circle cx="9.6" cy="2.6" r="0.8"/><circle cx="11.1" cy="4.3" r="0.8"/><circle cx="11.1" cy="6.6" r="0.8"/><circle cx="9.6" cy="8.3" r="0.8"/></g></svg>';
    }
    if (code === 'es') {
      return '<svg class="ks-lang-flag" viewBox="0 0 24 18" aria-hidden="true"><rect width="24" height="18" rx="2.5" fill="#AA151B"/><rect y="4.5" width="24" height="9" fill="#F1BF00"/><rect x="5" y="7" width="3" height="4" rx="0.8" fill="#AA151B"/></svg>';
    }
    if (code === 'ja') {
      return '<svg class="ks-lang-flag" viewBox="0 0 24 18" aria-hidden="true"><rect width="24" height="18" rx="2.5" fill="#FFFFFF"/><circle cx="12" cy="9" r="4.8" fill="#BC002D"/></svg>';
    }
    if (code === 'ko') {
      return '<svg class="ks-lang-flag" viewBox="0 0 24 18" aria-hidden="true"><rect width="24" height="18" rx="2.5" fill="#FFFFFF"/><circle cx="12" cy="9" r="4.2" fill="#CD2E3A"/><path d="M7.8,9 A4.2,4.2 0 0,0 16.2,9 A2.1,2.1 0 0,0 12,9 A2.1,2.1 0 0,1 7.8,9 Z" fill="#0047A0"/><g stroke="#111827" stroke-width="1" stroke-linecap="round"><line x1="4" y1="3.8" x2="6.6" y2="5.4"/><line x1="3.3" y1="5.2" x2="5.9" y2="6.8"/><line x1="17.4" y1="5.4" x2="20" y2="3.8"/><line x1="18.1" y1="6.8" x2="20.7" y2="5.2"/><line x1="3.3" y1="12.8" x2="5.9" y2="11.2"/><line x1="4" y1="14.2" x2="6.6" y2="12.6"/><line x1="18.1" y1="11.2" x2="20.7" y2="12.8"/><line x1="17.4" y1="12.6" x2="20" y2="14.2"/></g></svg>';
    }
    if (code === 'pt') {
      return '<svg class="ks-lang-flag" viewBox="0 0 24 18" aria-hidden="true"><rect width="24" height="18" rx="2.5" fill="#009C3B"/><polygon points="12,2.4 21.2,9 12,15.6 2.8,9" fill="#FFDF00"/><circle cx="12" cy="9" r="3.4" fill="#002776"/><path d="M8.9,8.4 Q12,7.2 15.1,9.5" fill="none" stroke="#FFFFFF" stroke-width="0.9"/></svg>';
    }
    return '<svg class="ks-lang-flag" viewBox="0 0 24 18" aria-hidden="true"><rect width="24" height="18" rx="2.5" fill="#FFFFFF"/><g fill="#B22234"><rect y="0" width="24" height="1.5"/><rect y="2.8" width="24" height="1.4"/><rect y="5.6" width="24" height="1.4"/><rect y="8.4" width="24" height="1.4"/><rect y="11.2" width="24" height="1.4"/><rect y="14.0" width="24" height="1.4"/><rect y="16.6" width="24" height="1.4"/></g><rect width="10.8" height="9.8" rx="1.2" fill="#3C3B6E"/><g fill="#FFFFFF"><circle cx="2.2" cy="2.1" r="0.65"/><circle cx="4.6" cy="2.1" r="0.65"/><circle cx="7.0" cy="2.1" r="0.65"/><circle cx="9.2" cy="2.1" r="0.65"/><circle cx="3.4" cy="4.0" r="0.65"/><circle cx="5.8" cy="4.0" r="0.65"/><circle cx="8.1" cy="4.0" r="0.65"/><circle cx="2.2" cy="5.9" r="0.65"/><circle cx="4.6" cy="5.9" r="0.65"/><circle cx="7.0" cy="5.9" r="0.65"/><circle cx="9.2" cy="5.9" r="0.65"/><circle cx="3.4" cy="7.8" r="0.65"/><circle cx="5.8" cy="7.8" r="0.65"/><circle cx="8.1" cy="7.8" r="0.65"/></g></svg>';
  }

  /**
   * 注入统一 6 语种彩色国旗浮层语言切换器样式。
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
      '.ks-lang-flag-wrap{display:inline-flex;align-items:center;flex-shrink:0}' +
      '.ks-lang-flag{width:20px;height:15px;border-radius:3px;flex-shrink:0;display:block;box-shadow:0 0 0 1px rgba(15,23,42,.12),0 1px 2px rgba(15,23,42,.08)}' +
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
   * 挂载或同步 KeenChat 官网 6 语种彩色国旗语言切换器。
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

  /** 将当前 6 语种文案与链接参数同步到页面各区域。 */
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

    var links = document.querySelectorAll('a[href^="/console/"]');
    links.forEach(function (a) {
      var base = a.getAttribute('href').replace(/([?&])lang=[a-z-]+/gi, '').replace(/[?&]$/, '');
      a.setAttribute('href', base + (base.indexOf('?') >= 0 ? '&' : '?') + 'lang=' + currentLang);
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
