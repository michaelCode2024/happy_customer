<script setup lang="ts">
import { siteLocales } from './siteLocales'
import { computed, defineAsyncComponent, onMounted, onUnmounted, ref } from 'vue'
import { KsSiteShell } from '@kitspry/ui'
import HomeView from './views/HomeView.vue'

const DownloadsView = defineAsyncComponent(() => import('./views/DownloadsView.vue'))

/**
 * KeenChat 商业官网根容器（首页与客户端下载页）。
 * 开发者文档入口统一跳转至服务端全屏三栏完整文档（/docs，涵盖全部 10 篇开放接口、SDK、Webhook 与集成文档，兼顾谷歌搜索直出收录）。
 */
type PageKey = 'home' | 'downloads'

const LANG_MAP: Record<string, string> = {
  zh: 'zh-CN',
  en: 'en-US',
  es: 'es-ES',
  ja: 'ja-JP',
  ko: 'ko-KR',
  pt: 'pt-BR'
}

const SHORT_LANG_MAP: Record<string, string> = {
  'zh-CN': 'zh',
  'en-US': 'en',
  'es-ES': 'es',
  'ja-JP': 'ja',
  'ko-KR': 'ko',
  'pt-BR': 'pt'
}

function resolvePageFromPath(pathname: string): PageKey {
  const clean = pathname.toLowerCase().replace(/^\/website(?=\/|$)/, '') || '/'
  if (clean.startsWith('/downloads')) return 'downloads'
  return 'home'
}

function resolveInitialLocale(): string {
  if (typeof window === 'undefined') return 'zh-CN'
  const q = new URLSearchParams(window.location.search).get('lang')?.trim().toLowerCase() || ''
  if (LANG_MAP[q]) return LANG_MAP[q]
  try {
    const saved = (window.localStorage.getItem('keenchat_site_lang') || '').trim().toLowerCase()
    if (LANG_MAP[saved]) return LANG_MAP[saved]
  } catch {}
  return 'zh-CN'
}

const activePage = ref<PageKey>(
  typeof window !== 'undefined' ? resolvePageFromPath(window.location.pathname) : 'home'
)
const locale = ref(resolveInitialLocale())
if (typeof document !== 'undefined') document.documentElement.lang = locale.value

const shortLang = computed(() => SHORT_LANG_MAP[locale.value] || locale.value.toLowerCase().slice(0, 2) || 'zh')

function handleLocaleUpdate(next: string) {
  const code = next.toLowerCase().slice(0, 2)
  locale.value = LANG_MAP[code] || 'zh-CN'
  if (typeof document !== 'undefined') document.documentElement.lang = locale.value
  try {
    const address = new URL(window.location.href)
    address.searchParams.set('lang', code)
    window.history.replaceState(window.history.state, '', address)
    window.localStorage.setItem('keenchat_site_lang', code)
  } catch {}
}

const shellCopy = computed(() => {
  const dict: Record<string, {
    brandName: string
    home: string
    downloads: string
    docs: string
    login: string
    col1Title: string
    pricing: string
    allDownloads: string
    apiDocs: string
    col2Title: string
    agentConsole: string
    freeTrial: string
  }> = {
    zh: { brandName: 'KeenChat AI 客服', home: '产品首页', downloads: '客户端下载', docs: '开放接口文档', login: '登录工作台', col1Title: '产品与方案', pricing: '商业定价方案', allDownloads: '全端客户端下载', apiDocs: '开发者接口文档', col2Title: '工作台入口', agentConsole: '坐席工作台', freeTrial: '免费注册试用' },
    en: { brandName: 'KeenChat AI Support', home: 'Home', downloads: 'Downloads', docs: 'API Docs', login: 'Open Console', col1Title: 'Product', pricing: 'Pricing Plans', allDownloads: 'Client Downloads', apiDocs: 'Developer Docs', col2Title: 'Workspace', agentConsole: 'Agent Console', freeTrial: 'Start Free Trial' },
    es: { brandName: 'KeenChat IA', home: 'Inicio', downloads: 'Descargas', docs: 'Docs API', login: 'Consola', col1Title: 'Producto', pricing: 'Planes y Precios', allDownloads: 'Descargar Apps', apiDocs: 'Documentación API', col2Title: 'Acceso', agentConsole: 'Consola Agente', freeTrial: 'Prueba Gratis' },
    ja: { brandName: 'KeenChat AI サポート', home: 'ホーム', downloads: 'ダウンロード', docs: 'API 仕様', login: 'コンソール', col1Title: '製品', pricing: '料金プラン', allDownloads: 'アプリ一覧', apiDocs: '開発者ドキュメント', col2Title: 'ワークスペース', agentConsole: 'オペレーター台', freeTrial: '無料トライアル' },
    ko: { brandName: 'KeenChat AI 고객지원', home: '홈', downloads: '다운로드', docs: 'API 문서', login: '콘솔 로그인', col1Title: '제품', pricing: '요금제', allDownloads: '클라이언트 다운로드', apiDocs: '개발자 문서', col2Title: '워크스페이스', agentConsole: '상담원 콘솔', freeTrial: '무료 체험 시작' },
    pt: { brandName: 'KeenChat IA', home: 'Início', downloads: 'Downloads', docs: 'Docs API', login: 'Abrir Console', col1Title: 'Produto', pricing: 'Planos e Preços', allDownloads: 'Baixar Apps', apiDocs: 'Documentação API', col2Title: 'Workspace', agentConsole: 'Console de Agente', freeTrial: 'Teste Grátis' },
  }
  return dict[shortLang.value] || dict.zh
})

const navItems = computed(() => [
  { key: 'home', label: shellCopy.value.home },
  { key: 'downloads', label: shellCopy.value.downloads },
  { key: 'docs', label: shellCopy.value.docs }
])

const footerColumns = computed(() => [
  {
    title: shellCopy.value.col1Title,
    links: [
      { key: 'home', label: shellCopy.value.pricing, href: '/#pricing' },
      { key: 'downloads', label: shellCopy.value.allDownloads },
      { key: 'docs', label: shellCopy.value.apiDocs }
    ]
  },
  {
    title: shellCopy.value.col2Title,
    links: [
      { key: 'agent', label: shellCopy.value.agentConsole, href: '/console/?surface=agent' },
      { key: 'register', label: shellCopy.value.freeTrial, href: '/console/?surface=agent&mode=register' }
    ]
  }
])

function goToConsole() {
  window.location.href = '/console/?surface=agent'
}

function goToFullDocs() {
  const shortLang = SHORT_LANG_MAP[locale.value] || 'zh'
  const suffix = shortLang === 'zh' ? '' : `?lang=${shortLang}`
  window.location.href = `/docs${suffix}`
}

function handleNavChange(key: string) {
  if (key === 'docs') {
    goToFullDocs()
    return
  }
  if (key === 'home' || key === 'downloads') {
    activePage.value = key
    const target = key === 'home' ? '/' : '/downloads/'
    if (window.location.pathname !== target) {
      window.history.pushState({}, '', target)
      window.scrollTo(0, 0)
    }
  }
}

function handlePopState() {
  activePage.value = resolvePageFromPath(window.location.pathname)
}

onMounted(() => {
  window.addEventListener('popstate', handlePopState)
})

onUnmounted(() => {
  window.removeEventListener('popstate', handlePopState)
})
</script>

<template>
  <KsSiteShell
    :locales="siteLocales"
    :brand-name="shellCopy.brandName"
    brand-tag="Cloud"
    brand-logo="/website/favicon-64.png"
    :nav-items="navItems"
    :active-nav="activePage"
    nav-variant="segmented"
    :locale="shortLang === 'zh' ? 'zh-CN' : shortLang"
    @brand-click="handleNavChange('home')"
    :login-text="shellCopy.login"
    :footer-columns="footerColumns"
    copyright="© 2026 KeenChat · KitSpry Cloud"
    @update:active-nav="handleNavChange"
    @update:locale="handleLocaleUpdate"
    @login="goToConsole"
  >
    <HomeView v-if="activePage === 'home'" :locale="locale" @navigate="handleNavChange" />
    <DownloadsView v-else :locale="locale" />
  </KsSiteShell>
</template>

<style>
/* 仅作用于 KeenChat 商业站，文档和其他产品使用各自的外壳。 */
#app .ks-site-shell {
  --kc-gradient:linear-gradient(110deg,#773cff,#6904dc);
  --kc-line:#e1def5;
  --kc-primary:#641bcf;
  background:linear-gradient(transparent 155px,#f8f8ff 320px),url('/kc-wave.webp') center 30px / 100% 290px no-repeat,#f8f8ff;
  color:#151831
}
#app .ks-site-topbar__inner{min-height:60px}
#app .ks-site-topbar::after{background:#e3def7;height:1px}
#app .ks-site-shell .ks-btn,#app .ks-site-nav__btn,#app .ks-site-nav--segmented {
  border-radius:999px;box-shadow:none;font-weight:600
}
#app .ks-site-shell .ks-btn--primary,#app .ks-site-nav__btn.is-active,
#app .ks-site-auth-slot .ks-btn,#app .ks-site-mobile-nav__item.is-active{
  background:var(--kc-gradient);color:white;border-color:transparent;box-shadow:none
}
#app .ks-site-shell .ks-btn--primary::before,#app .ks-site-shell .ks-btn--primary::after{display:none}
#app .ks-site-shell .ks-btn--ghost{background:white;border:1px solid #d7c4f7;color:var(--kc-primary)}
#app .ks-site-shell .ks-btn--lg{min-height:42px;height:auto;padding:10px 20px}
#app .ks-site-shell :is(a,button,summary):focus-visible{outline:3px solid #9860ef;outline-offset:2px}
#app .ks-site-main{padding-bottom:28px}
.ks-site-shell .kc-panel{border:1px solid var(--kc-line);border-radius:18px;background-color:#fff;box-shadow:0 4px 16px #38239706;min-width:0}
@media(max-width:760px){
  #app .ks-site-main{padding:20px 15px}
  #app .ks-site-shell{background-size:auto,auto 290px,auto}
  #app .ks-site-brand__name{font-size:15px}
  #app .ks-site-footer__grid{gap:12px}
}

@media (max-width: 760px) {
  .ks-site-shell .ks-site-topbar__inner { padding-inline: 10px; gap: 6px; }
  .ks-site-shell .ks-site-topbar__left, .ks-site-shell .ks-site-brand { min-width: 0; max-width: 100%; flex-shrink: 1; }
  .ks-site-shell .ks-site-brand__name { min-width: 0; flex-shrink: 1; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
  .ks-site-shell .ks-site-brand > .ks-tag, .ks-site-shell .ks-site-quick-link,
  .ks-site-shell .ks-locale__sub { display: none; }
  .ks-site-shell .ks-site-topbar__right, .ks-site-shell .ks-site-i18n-zone { gap: 4px; }
  .ks-site-shell .ks-site-auth-slot button, .ks-site-shell .ks-locale__trigger { padding-inline: 6px; white-space: nowrap; }
  .ks-site-shell .ks-site-footer__col { min-width: 0; overflow-wrap: anywhere; }
}
@media (max-width: 520px) {
  .ks-site-shell .ks-locale__native { position: absolute; width: 1px; height: 1px; overflow: hidden; clip-path: inset(50%); }
}
</style>
