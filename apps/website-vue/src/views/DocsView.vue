<script setup lang="ts">
import { ref } from 'vue'
import { KsApiDocsShell } from '@kitspry/ui'
import { KEENCHAT_API_DOC_GROUPS } from '../data/docsData'

/**
 * KeenChat 方案 A 全屏三栏开放接口文档视图。
 */
defineProps<{
  locale: string
}>()

const emit = defineEmits<{
  (e: 'update:locale', val: string): void
  (e: 'back-home'): void
}>()

const activeKey = ref('embed-widget')

function goToConsole() {
  window.location.href = '/console/?surface=agent'
}
</script>

<template>
  <KsApiDocsShell
    brand-title="KeenChat · 开发者文档"
    version="v2.4"
    brand-logo="/website/favicon-64.png"
    :groups="KEENCHAT_API_DOC_GROUPS"
    :active-key="activeKey"
    :locale="locale"
    secondary-action-text="返回官网"
    primary-action-text="进入坐席工作台"
    @update:active-key="(k: string) => (activeKey = k)"
    @update:locale="(l: string) => emit('update:locale', l)"
    @secondary-action="emit('back-home')"
    @primary-action="goToConsole"
  />
</template>
