import { defineConfig } from 'vite'
import vue from '@vitejs/plugin-vue'

export default defineConfig({
  // Compatibility for the pinned UI 1.0.0 bundle until its next release.
  optimizeDeps: { exclude: ['@kitspry/ui'] },
  plugins: [vue(), {
    name: 'pricing-cycle-labels',
    enforce: 'pre',
    transform(code, id) {
      if (!id.split('?')[0].endsWith('/@kitspry/ui/dist/kitspry-ui.es.js')) return
      return code.replace(/yearly: "(按年订阅|Yearly|Anual|年額プラン|연간 구독) ?[（(][^"]+[）)]"/g, 'yearly: "$1"')
    },
  }],
  base: '/website/',
  build: {
    outDir: 'dist',
    sourcemap: false,
    chunkSizeWarningLimit: 900
  }
})
