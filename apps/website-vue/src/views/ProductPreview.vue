<script setup lang="ts">
import { computed, ref } from 'vue'

const props = defineProps<{ lang: 'zh' | 'en' | 'ja' | 'es' | 'ko' | 'pt' }>()
const captions = computed(() => ({
  zh: ['客户会话', '坐席工作台', 'AI 助手', '放大预览', '关闭'],
  en: ['Chats', 'Workspace', 'AI assistant', 'Enlarge preview', 'Close'],
  es: ['Chats', 'Consola', 'Asistente IA', 'Ampliar', 'Cerrar'],
  ja: ['会話', '管理画面', 'AI 支援', '拡大', '閉じる'],
  ko: ['대화', '상담 화면', 'AI 도우미', '확대', '닫기'],
  pt: ['Conversas', 'Painel', 'Assistente IA', 'Ampliar', 'Fechar']
})[props.lang])
const slides = ['kc-laptop.webp', 'showcase/agent-console.jpg', 'ai-reply.webp']
const active = ref(0)
const viewer = ref<HTMLDialogElement>()
</script>

<template>
  <section class="preview kc-panel">
    <button class="frame" :aria-label="captions[3]" @click="viewer?.showModal()">
      <img :src="'/website/' + slides[active]" :class="{ inset: active }" :alt="captions[active]" />
      <svg viewBox="0 0 24 24" width="34" height="34" fill="none" stroke="currentColor" stroke-width="2" aria-hidden="true">
        <path d="M4 9V4h5m6 0h5v5m0 6v5h-5m-6 0H4v-5" />
      </svg>
    </button>
    <div class="captions">
      <button v-for="(_, i) in slides" :key="i" :aria-pressed="active === i" @click="active = i">
        <img :src="'/website/' + ['chat','knowledge','more'][i] + '.png'" alt="" width="22" height="22">
        {{ captions[i] }}
      </button>
    </div>
    <dialog ref="viewer" :aria-label="captions[active]" @click.self="viewer?.close()">
      <img :src="'/website/' + slides[active]" :alt="captions[active]">
      <button :aria-label="captions[4]" @click="viewer?.close()">×</button>
    </dialog>
  </section>
</template>

<style scoped>
.preview{display:flex;flex-direction:column;overflow:hidden;min-width:0}
button{border:0;color:inherit;background:white;cursor:pointer;font:inherit}
.frame{display:block;position:relative;flex:1;min-height:0;padding:0;aspect-ratio:2/1;background:#f0efff}
.frame img{display:block;position:absolute;inset:0;width:100%;height:100%;object-fit:cover}
.frame img.inset{object-fit:contain}
svg,dialog button{position:absolute;top:12px;right:12px;box-sizing:border-box;border-radius:50%;background:#fffffff2;padding:7px;color:#33365a}
.captions{display:flex;min-height:50px}
.captions button{flex:1;display:flex;align-items:center;justify-content:center;gap:7px;position:relative;font-size:14px;font-weight:600;padding:8px 4px}
.captions [aria-pressed=true]{color:#641bcf}
.captions [aria-pressed=true]::after{content:"";position:absolute;bottom:0;left:20%;right:20%;background:#701ceb;height:3px;border-radius:4px}
dialog{margin:auto;padding:0;border:0;border-radius:16px;max-width:94vw;background:#fff}
dialog::backdrop{background:#1d1739aa}
dialog img{display:block;max-width:94vw;max-height:86dvh}
dialog button{line-height:20px;width:34px;font-size:22px;box-shadow:0 1px 6px #12123120}
@media(max-width:600px){.frame{aspect-ratio:1.7}.captions button{font-size:12px;gap:3px}.captions img{width:17px;height:17px}}
</style>
