<script setup lang="ts">
import { onMounted, onUnmounted, ref } from 'vue'
import { KsSiteShell } from '@kitspry/ui'
import HomeView from './views/HomeView.vue'
import DownloadsView from './views/DownloadsView.vue'
import DocsView from './views/DocsView.vue'

/**
 * KeenChat 商业官网与全屏开发者文档根容器。
 * 自动同步浏览器路径（/、/downloads/、/docs）与 ?lang= 语种参数，支持首页、客户端下载与全屏开放接口文档切换。
 */
type PageKey = 'home' | 'downloads' | 'docs'

const LANG_MAP: Record<string, string> = {
  zh: 'zh-CN',
  en: 'en-US',
  es: 'es-ES',
  ja: 'ja-JP',
  ko: 'ko-KR',
  pt: 'pt-BR'
}

function resolvePageFromPath(pathname: string): PageKey {
  const clean = pathname.toLowerCase().replace(/^\/website(?=\/|$)/, '') || '/'
  if (clean.startsWith('/downloads')) return 'downloads'
  if (clean.startsWith('/docs')) return 'docs'
  return 'home'
}

function resolveInitialLocale(): string {
  if (typeof window === 'undefined') return 'zh-CN'
  const q = new URLSearchParams(window.location.search).get('lang')?.trim().toLowerCase() || ''
  return LANG_MAP[q] || 'zh-CN'
}

const activePage = ref<PageKey>(
  typeof window !== 'undefined' ? resolvePageFromPath(window.location.pathname) : 'home'
)
const locale = ref(resolveInitialLocale())

const navItems = [
  { key: 'home', label: '产品首页' },
  { key: 'downloads', label: '客户端下载' },
  { key: 'docs', label: '开放接口文档' }
]

const footerColumns = [
  {
    title: '产品与方案',
    links: [
      { key: 'home', label: '商业定价方案', href: '#pricing' },
      { key: 'downloads', label: '全端客户端下载' },
      { key: 'docs', label: '开发者接口文档' }
    ]
  },
  {
    title: '工作台入口',
    links: [
      { key: 'agent', label: '坐席工作台', href: '/console/?surface=agent' },
      { key: 'register', label: '免费注册试用', href: '/console/?surface=agent&mode=register' }
    ]
  }
]

function goToConsole() {
  window.location.href = '/console/?surface=agent'
}

function handleNavChange(key: string) {
  if (key === 'home' || key === 'downloads' || key === 'docs') {
    activePage.value = key
    const target = key === 'home' ? '/' : key === 'downloads' ? '/downloads/' : '/docs'
    if (window.location.pathname !== target) {
      window.history.pushState({}, '', target)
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
  <DocsView
    v-if="activePage === 'docs'"
    :locale="locale"
    @update:locale="(l: string) => (locale = l)"
    @back-home="handleNavChange('home')"
  />
  <KsSiteShell
    v-else
    brand-name="KeenChat AI 客服"
    brand-tag="Cloud"
    brand-logo="/website/favicon-64.png"
    :nav-items="navItems"
    :active-nav="activePage"
    nav-variant="segmented"
    :locale="locale"
    quick-link-text="开放接口"
    login-text="登录工作台"
    :footer-columns="footerColumns"
    copyright="© 2026 KeenChat · KitSpry Cloud"
    @update:active-nav="handleNavChange"
    @update:locale="(l: string) => (locale = l)"
    @quick-link="handleNavChange('docs')"
    @login="goToConsole"
  >
    <HomeView v-if="activePage === 'home'" :locale="locale" @navigate="handleNavChange" />
    <DownloadsView v-else />
  </KsSiteShell>
</template>
