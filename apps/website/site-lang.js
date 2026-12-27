(function () {
  'use strict';

  var STORAGE_KEY = 'tongyu.site.lang';
  var CURRENCY_BY_LANG = {
    en: { code: 'USD', symbol: '$', rate: 1.0, zeroDecimals: false },
    zh: { code: 'CNY', symbol: '¥', rate: 7.25, zeroDecimals: true },
    es: { code: 'EUR', symbol: '€', rate: 0.92, zeroDecimals: false },
    ja: { code: 'JPY', symbol: '¥', rate: 152.0, zeroDecimals: true },
    ko: { code: 'KRW', symbol: '₩', rate: 1400.0, zeroDecimals: true },
    pt: { code: 'BRL', symbol: 'R$', rate: 5.80, zeroDecimals: false }
  };

  /**
   * 按指定语种将美元基准金额换算并格式化为对应本地货币字符串。
   * @param {number|string} usdAmount 美元基准金额
   * @param {string} [lang='en'] 目标语种代码
   * @returns {string} 格式化后的本地货币字符串
   */
  function formatUsd(usdAmount, lang) {
    var spec = CURRENCY_BY_LANG[lang] || CURRENCY_BY_LANG.en;
    var n = Number(usdAmount);
    if (!Number.isFinite(n)) return String(usdAmount || '');
    var converted = n * spec.rate;
    if (spec.code === 'USD') {
      return spec.symbol + Number(converted.toFixed(2)).toLocaleString('en-US', { maximumFractionDigits: 2 });
    }
    if (spec.zeroDecimals || converted === 0 || Math.abs(converted) >= 1) {
      return spec.symbol + Math.round(converted).toLocaleString('en-US');
    }
    return spec.symbol + Number(converted.toFixed(2)).toLocaleString('en-US', { maximumFractionDigits: 2 });
  }

  /**
   * 将非英语文案中内嵌的美元金额（如 $29、$299、$1,499）自动替换为当前语种对应本地货币。
   * @param {string} text 待处理文本
   * @param {string} [lang='en'] 当前激活语种
   * @returns {string} 本地化后的文本
   */
  function localizeUsdText(text, lang) {
    if (!text || lang === 'en' || String(text).indexOf('$') === -1) return String(text || '');
    return String(text).replace(/\$(\d[\d,]*(?:\.\d+)?)(k)?/g, function (full, rawNum, suffixK) {
      var base = Number(String(rawNum).replace(/,/g, ''));
      if (!Number.isFinite(base)) return full;
      return formatUsd(suffixK ? base * 1000 : base, lang);
    });
  }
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
   * 共享顶栏与深色页脚的 6 语种词典，与总官网 Luminous 门户保持术语和结构一致。
   */
  var SHELL_COPY = {
    en: {
      navHome: 'Workspace Portal',
      navDownloads: 'Client Apps',
      navDocs: 'OpenAPI Docs',
      navHelp: 'Support & Help',
      navSuite: 'Plans & Pricing',
      navConsole: 'Open Workbench',
      footerTagline: 'Commercial AI live support delivered via managed cloud or private server deployment on predictable annual plans.',
      footerColWorkspace: 'KeenChat Workspaces',
      footerWsConsole: 'Agent Reception Workbench',
      footerWsDownloads: 'Android, iOS & WP Apps',
      footerWsDocs: 'Web SDK & OpenAPI Docs',
      footerWsHelp: 'Support & Help Center',
      footerColSuite: 'KitSpry Suite',
      footerSuiteHome: 'KitSpry Official Website',
      footerSuiteKeenchat: 'KeenChat Product Overview',
      footerSuitePaykit: 'SpaceIAX Multi-Chain Gateway',
      footerSuitePartners: 'Tianwen Sports AI Terminal',
      footerColSales: 'Sales & Technical Support',
      footerSalesDesc: 'Annual managed cloud onboarding, private VPS deployment & integration support:',
      footerSalesBtn: 'Open Live AI Support',
      footerHours: 'Response Hours: 10:00 - 22:00 (UTC+8) · Live chat powered by KeenChat AI',
      footerRights: 'All rights reserved.',
      footerAbout: 'About',
      footerPrivacy: 'Privacy Policy',
      footerTerms: 'Terms of Service',
      footerContact: 'Contact Sales',
      footerPrivacyNotice: 'Privacy & Analytics Notice: This public site collects anonymized traffic metrics and error diagnostics only to maintain service reliability. Session replay is never enabled on sign-in, checkout, or console pages.'
    },
    zh: {
      navHome: '工作台入口',
      navDownloads: '客户端下载',
      navDocs: '接口文档',
      navHelp: '帮助支持',
      navSuite: '方案与报价',
      navConsole: '进入工作台',
      footerTagline: '专注商业级 AI 客服系统的云端托管开通、客户服务器私有化部署与品牌白标合作，提供全年版本升级与 7×24 运维保障。',
      footerColWorkspace: 'KeenChat 工作端直达',
      footerWsConsole: '坐席接待工作台',
      footerWsDownloads: '桌面端、移动端与 WP 插件下载',
      footerWsDocs: '开放接口与嵌入文档',
      footerWsHelp: '技术支持与帮助中心',
      footerColSuite: 'KitSpry 产品矩阵',
      footerSuiteHome: 'KitSpry 商业软件总官网',
      footerSuiteKeenchat: 'KeenChat 产品介绍与报价',
      footerSuitePaykit: '星汇多链免托管收银',
      footerSuitePartners: '天问体育 AI 数据终端',
      footerColSales: '商务与技术支持',
      footerSalesDesc: '云托管年度开通、独立服务器私有化部署与接入联调支持：',
      footerSalesBtn: '打开在线商务咨询',
      footerHours: '响应时效: 10:00 - 22:00 (UTC+8) · 在线咨询由 KeenChat AI 客服实时驱动',
      footerRights: '保留所有权利。',
      footerAbout: '关于我们',
      footerPrivacy: '隐私政策',
      footerTerms: '服务条款',
      footerContact: '联系销售',
      footerPrivacyNotice: '隐私与统计说明：本公开站点仅采集匿名访问指标与前端错误诊断以保障服务稳定性，绝不在控制台、登录或收银页启用录屏；使用即表示已知悉我们的隐私政策。'
    },
    es: {
      navHome: 'Portal',
      navDownloads: 'Aplicaciones',
      navDocs: 'Documentación API',
      navHelp: 'Soporte',
      navSuite: 'Planes y Precios',
      navConsole: 'Abrir Consola',
      footerTagline: 'Soporte al cliente con IA en nube gestionada o despliegue privado en servidor con planes anuales transparentes.',
      footerColWorkspace: 'Espacios KeenChat',
      footerWsConsole: 'Consola de Agentes',
      footerWsDownloads: 'Apps Android, iOS y WP',
      footerWsDocs: 'SDK Web y OpenAPI',
      footerWsHelp: 'Centro de Ayuda',
      footerColSuite: 'Suite KitSpry',
      footerSuiteHome: 'Sitio Oficial KitSpry',
      footerSuiteKeenchat: 'Resumen KeenChat IA',
      footerSuitePaykit: 'Pasarela SpaceIAX Multicadena',
      footerSuitePartners: 'Terminal Tianwen Sports IA',
      footerColSales: 'Ventas y Soporte',
      footerSalesDesc: 'Alta anual en nube, despliegue privado en VPS y soporte de integración:',
      footerSalesBtn: 'Abrir Soporte en Vivo',
      footerHours: 'Horario: 10:00 - 22:00 (UTC+8) · Chat impulsado por KeenChat AI',
      footerRights: 'Todos los derechos reservados.',
      footerAbout: 'Nosotros',
      footerPrivacy: 'Privacidad',
      footerTerms: 'Términos',
      footerContact: 'Contactar',
      footerPrivacyNotice: 'Aviso de privacidad y analítica: Este sitio público solo recopila métricas anónimas de tráfico y diagnóstico de errores para garantizar la estabilidad del servicio. Nunca se activa grabación en páginas de acceso, pago o consola.'
    },
    ja: {
      navHome: 'ポータル',
      navDownloads: 'アプリ導入',
      navDocs: 'API 仕様',
      navHelp: 'ヘルプ',
      navSuite: '料金プラン',
      navConsole: '管理画面へ',
      footerTagline: 'クラウド版と自社サーバー私有化の両方に対応した法人向け AI カスタマーサポート基盤。',
      footerColWorkspace: 'KeenChat ワークスペース',
      footerWsConsole: 'オペレーター対応画面',
      footerWsDownloads: 'Android・iOS・WP 導入',
      footerWsDocs: 'Web SDK・OpenAPI',
      footerWsHelp: 'サポートセンター',
      footerColSuite: 'KitSpry 製品群',
      footerSuiteHome: 'KitSpry 公式サイト',
      footerSuiteKeenchat: 'KeenChat 製品詳細',
      footerSuitePaykit: 'SpaceIAX マルチチェーン決済',
      footerSuitePartners: '天問スポーツ AI 端末',
      footerColSales: '営業・技術サポート',
      footerSalesDesc: '年間クラウド契約、プライベート VPS 構築、導入連携のご相談：',
      footerSalesBtn: 'オンライン相談を開く',
      footerHours: '対応時間: 10:00 - 22:00 (UTC+8) · KeenChat AI によるリアルタイム対応',
      footerRights: 'All rights reserved.',
      footerAbout: '会社概要',
      footerPrivacy: 'プライバシー',
      footerTerms: '利用規約',
      footerContact: 'お問い合わせ',
      footerPrivacyNotice: 'プライバシーと計測について：本公開サイトではサービス品質維持のため匿名のアクセス指標およびエラー診断のみを取得します。ログイン・決済・管理画面では録画を一切行いません。'
    },
    ko: {
      navHome: '포털',
      navDownloads: '앱 다운로드',
      navDocs: 'API 문서',
      navHelp: '고객지원',
      navSuite: '요금제',
      navConsole: '콘솔 열기',
      footerTagline: '클라우드 호스팅 및 단독 서버 구축을 지원하는 기업용 AI 고객지원 솔루션입니다.',
      footerColWorkspace: 'KeenChat 워크스페이스',
      footerWsConsole: '상담원 응대 워크벤치',
      footerWsDownloads: '모바일 및 플러그인 다운로드',
      footerWsDocs: 'Web SDK 및 OpenAPI',
      footerWsHelp: '지원 및 도움말',
      footerColSuite: 'KitSpry 제품군',
      footerSuiteHome: 'KitSpry 공식 사이트',
      footerSuiteKeenchat: 'KeenChat 제품 소개',
      footerSuitePaykit: 'SpaceIAX 멀티체인 결제',
      footerSuitePartners: '천문 스포츠 AI 터미널',
      footerColSales: '영업 및 기술 지원',
      footerSalesDesc: '연간 클라우드 도입, 프라이빗 서버 구축 및 연동 기술 지원:',
      footerSalesBtn: '실시간 상담 열기',
      footerHours: '응답 시간: 10:00 - 22:00 (UTC+8) · KeenChat AI 실시간 지원',
      footerRights: 'All rights reserved.',
      footerAbout: '소개',
      footerPrivacy: '개인정보처리방침',
      footerTerms: '이용약관',
      footerContact: '문의하기',
      footerPrivacyNotice: '개인정보 및 통계 안내: 본 공개 사이트는 서비스 안정성 유지를 위해 익명화된 방문 지표 및 오류 진단만 수집합니다. 로그인, 결제, 콘솔 화면에서는 세션 녹화를 절대 사용하지 않습니다.'
    },
    pt: {
      navHome: 'Portal',
      navDownloads: 'Aplicativos',
      navDocs: 'Docs API',
      navHelp: 'Ajuda',
      navSuite: 'Planos e Preços',
      navConsole: 'Abrir Console',
      footerTagline: 'Suporte ao cliente com IA em nuvem gerenciada ou implantação privada em servidor com planos anuais fixos.',
      footerColWorkspace: 'Espaços KeenChat',
      footerWsConsole: 'Bancada de Atendimento',
      footerWsDownloads: 'Apps Android, iOS e WP',
      footerWsDocs: 'Web SDK e OpenAPI',
      footerWsHelp: 'Central de Suporte',
      footerColSuite: 'Suíte KitSpry',
      footerSuiteHome: 'Site Oficial KitSpry',
      footerSuiteKeenchat: 'Visão Geral KeenChat',
      footerSuitePaykit: 'Gateway SpaceIAX Multicadeia',
      footerSuitePartners: 'Terminal Tianwen Sports IA',
      footerColSales: 'Vendas e Suporte',
      footerSalesDesc: 'Ativação anual em nuvem, implantação privada em VPS e suporte de integração:',
      footerSalesBtn: 'Abrir Suporte ao Vivo',
      footerHours: 'Horário: 10:00 - 22:00 (UTC+8) · Chat operado por KeenChat AI',
      footerRights: 'Todos os direitos reservados.',
      footerAbout: 'Sobre',
      footerPrivacy: 'Privacidade',
      footerTerms: 'Termos de Uso',
      footerContact: 'Falar com Vendas',
      footerPrivacyNotice: 'Aviso de Privacidade e Análise: Este site público coleta apenas métricas anônimas de tráfego e diagnóstico de erros para manter a estabilidade do serviço. A gravação de sessão nunca é ativada em login, checkout ou console.'
    }
  };

  /**
   * 将任意语言标识归一化为支持的 6 语种代码之一。
   * @param {string} raw 原始语言标识
   * @returns {string} 归一化后的语言代码或空字符串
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
   * 按 URL `?lang=`、本地持久化存储与浏览器语言优先级解析初始语言。
   * @returns {string} 6 语种代码之一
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
   * 注入双标注防换行 6 语种国旗切换器样式，并屏蔽外部 summary 伪元素污染。
   */
  function injectStyles() {
    if (document.getElementById('ks-site-lang-style')) return;
    var st = document.createElement('style');
    st.id = 'ks-site-lang-style';
    st.textContent =
      '.ks-lang-dd{position:relative;display:inline-flex;align-items:center;flex-shrink:0}' +
      '.ks-lang-trigger{list-style:none;outline:none;display:inline-flex;align-items:center;gap:8px;height:36px;padding:0 12px 0 10px;border-radius:999px;background:#fff;border:1px solid #e2e7ff;color:#131b2e;font-size:13px;font-weight:600;line-height:1;cursor:pointer;user-select:none;white-space:nowrap;box-shadow:0 2px 8px rgba(19,27,46,.05);transition:border-color .18s,box-shadow .18s,background-color .18s}' +
      '.ks-lang-trigger::-webkit-details-marker{display:none}' +
      '.ks-lang-trigger::before,.ks-lang-trigger::after{content:none !important;display:none !important}' +
      '.ks-lang-trigger:hover{border-color:#a5b4fc;background:#faf8ff;box-shadow:0 4px 12px rgba(99,91,255,.10)}' +
      '.ks-lang-dd[open] .ks-lang-trigger,.ks-lang-trigger:focus-visible{border-color:#635bff;background:#fff;box-shadow:0 0 0 3px rgba(99,91,255,.14)}' +
      '.ks-lang-flag-wrap{display:inline-flex;align-items:center;flex-shrink:0}' +
      '.ks-lang-flag{width:20px;height:15px;border-radius:3px;flex-shrink:0;display:block;box-shadow:0 0 0 1px rgba(15,23,42,.12),0 1px 2px rgba(15,23,42,.08)}' +
      '.ks-lang-chev{width:14px;height:14px;color:#64748b;transition:transform .2s,color .2s;flex-shrink:0}' +
      '.ks-lang-dd[open] .ks-lang-chev{transform:rotate(180deg);color:#635bff}' +
      '.ks-lang-menu{position:absolute;top:calc(100% + 10px);right:0;z-index:90;min-width:240px;width:max-content;padding:6px;border-radius:14px;background:#fff;border:1px solid #e2e7ff;box-shadow:0 16px 40px -8px rgba(19,27,46,.14),0 4px 12px rgba(99,91,255,.06);display:flex;flex-direction:column;gap:4px}' +
      '.ks-lang-item{width:100%;border:none;background:transparent;cursor:pointer;text-align:left;text-decoration:none;display:flex;align-items:center;justify-content:space-between;gap:12px;min-height:38px;padding:8px 11px;border-radius:10px;color:#131b2e;font-size:13px;font-weight:500;line-height:1.25;white-space:nowrap;box-shadow:none;transform:none;outline:none;transition:background .15s,color .15s}' +
      '.ks-lang-item:hover{background:#f4f5ff;color:#131b2e;text-decoration:none;box-shadow:none}' +
      '.ks-lang-item.is-active,.ks-lang-item.is-active:hover{background:#eef0ff;color:#5347ee;font-weight:700}' +
      '.ks-lang-left{display:inline-flex;align-items:center;gap:9px;min-width:0;white-space:nowrap}' +
      '.ks-lang-sub{font-size:11.5px;font-weight:500;color:#94a3b8;white-space:nowrap}' +
      '.ks-lang-item.is-active .ks-lang-sub{color:#635bff}' +
      '.ks-lang-check{width:15px;height:15px;color:#635bff;flex-shrink:0;opacity:0}' +
      '.ks-lang-item.is-active .ks-lang-check{opacity:1}' +
      '@media (max-width:480px){.ks-lang-trigger{height:34px;padding:0 9px 0 8px;gap:6px;font-size:12px}}';
    document.head.appendChild(st);
  }

  /**
   * 为站内与总官网链接同步当前语种前缀或 `?lang=` 参数。
   * @param {string} lang 当前激活语种
   */
  function propagateLinks(lang) {
    var prefix = lang === 'en' ? '' : lang + '/';
    document.querySelectorAll('a[href]').forEach(function (a) {
      var raw = a.getAttribute('href') || '';
      if (!raw || raw.charAt(0) === '#' || raw.indexOf('mailto:') === 0 || raw.indexOf('tel:') === 0) return;
      if (raw.indexOf('https://kitspry.com/') === 0) {
        var routeSuffix = '';
        var m = raw.match(/^https:\/\/kitspry\.com\/(?:(?:zh|es|ja|ko|pt)\/)?(.*)$/);
        if (m && m[1]) routeSuffix = m[1];
        a.href = 'https://kitspry.com/' + prefix + routeSuffix;
        return;
      }
      if (raw.charAt(0) !== '/') return;
      if (raw.indexOf('/website/keenchat-live-chat.zip') === 0 || raw.indexOf('/website/apple-guide/') === 0) return;
      try {
        var u = new URL(raw, window.location.origin);
        u.searchParams.set('lang', lang);
        a.href = u.pathname + u.search + u.hash;
      } catch (_) {}
    });
  }

  /**
   * 同步更新页面共享顶栏与深色页脚的 6 语种文案。
   * @param {string} lang 当前激活语种
   */
  function applyShellCopy(lang) {
    var shellDict = SHELL_COPY[lang] || SHELL_COPY.en;
    document.querySelectorAll('[data-ks-shell]').forEach(function (el) {
      var key = el.getAttribute('data-ks-shell');
      if (key && shellDict[key] != null) el.textContent = shellDict[key];
    });
  }

  /**
   * 挂载 6 语种国旗切换器并执行页面词典、共享外壳与链接的本地化更新。
   * @param {{ copy?: Record<string, object>, onApply?: Function }} [options] 页面词典与回调
   * @returns {{ getLang: Function, apply: Function }} 语言控制器实例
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
      applyShellCopy(meta.code);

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
      document.querySelectorAll('[data-usd-price]').forEach(function (el) {
        var rawUsd = el.getAttribute('data-usd-price');
        if (rawUsd != null && rawUsd !== '') {
          el.textContent = formatUsd(rawUsd, meta.code);
        }
      });
      propagateLinks(meta.code);
      if (typeof onApply === 'function') onApply(meta.code, dict);
      try {
        document.dispatchEvent(new CustomEvent('ks:langchange', { detail: { lang: meta.code } }));
      } catch (_) {}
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
    getLang: detectLang,
    formatUsd: formatUsd,
    localizeUsdText: localizeUsdText,
    init: initSiteLang
  };
})();
