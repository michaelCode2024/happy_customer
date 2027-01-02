<script setup lang="ts">
import { computed, ref, onMounted, onUnmounted } from 'vue'
import { downloadCopy } from './downloadCopy'
import PlatformMark from './PlatformMark.vue'
import ProductPreview from './ProductPreview.vue'

/**
 * KeenChat 全端客户端下载页视图。
 * 支持中、英、西、日、韩、葡 6 语种实时切换，对接四端真实分发包与可扫描二维码。
 */
const props = withDefaults(
  defineProps<{
    /** 当前激活语言标识（如 zh-CN、en-US、es-ES、ja-JP、ko-KR、pt-BR） */
    locale?: string
  }>(),
  {
    locale: 'zh-CN'
  }
)

type LangKey = 'zh' | 'en' | 'es' | 'ja' | 'ko' | 'pt'

const hints = {
  "zh": {
    "ios": "已开始获取 iOS 安装配置，请在 iPhone / iPad Safari 中打开完成安装，或用手机扫描右侧二维码直达。",
    "android": "正在下载 Android 客户端安装包（keenchat-android.apk），下载完成后点击即可安装。",
    "macos": "正在下载 macOS 桌面端应用包（keenchat-macos.zip），解压后将 KeenChat 拖入应用程序即可启动。",
    "windows": "正在下载 Windows 桌面端安装程序（keenchat-windows.exe），运行后自动生成桌面图标并启动工作台。"
  },
  "en": {
    "ios": "iOS configuration profile started. Open it in Safari on iPhone or iPad to install, or scan the QR code.",
    "android": "Downloading KeenChat for Android (keenchat-android.apk). Open the package once completed to install.",
    "macos": "Downloading KeenChat for macOS (keenchat-macos.zip). Unzip and move KeenChat.app to Applications.",
    "windows": "Downloading KeenChat for Windows (keenchat-windows.exe). Run the installer to launch the desktop workbench."
  },
  "es": {
    "ios": "Descargando perfil de iOS. Ábrelo en Safari desde tu iPhone o iPad para instalarlo o escanea el código QR.",
    "android": "Descargando el instalador para Android (keenchat-android.apk). Ábrelo al finalizar para instalar.",
    "macos": "Descargando KeenChat para macOS (keenchat-macos.zip). Descomprime y mueve KeenChat.app a Aplicaciones.",
    "windows": "Descargando KeenChat para Windows (keenchat-windows.exe). Ejecútalo para abrir la consola de escritorio."
  },
  "ko": {
    "ios": "iOS 설치 프로필 다운로드를 시작했습니다. iPhone / iPad Safari에서 열어 설치하거나 QR 코드를 스캔하세요.",
    "android": "Android 설치 파일(keenchat-android.apk)을 다운로드합니다. 완료 후 파일을 열어 설치하세요.",
    "macos": "macOS 앱 패키지(keenchat-macos.zip)를 다운로드합니다. 압축 해제 후 응용 프로그램 폴더로 이동하세요.",
    "windows": "Windows 설치 프로그램(keenchat-windows.exe)을 다운로드합니다. 실행하면 바탕화면 아이콘 생성 후 바로 시작됩니다."
  },
  "ja": {
    "ios": "iOS 構成プロファイルを取得しました。iPhone / iPad の Safari で開いてインストールしてください。",
    "android": "Android 用インストーラー（keenchat-android.apk）のダウンロードを開始しました。",
    "macos": "macOS 用アプリ（keenchat-macos.zip）をダウンロードしています。展開してアプリケーションへ移動してください。",
    "windows": "Windows 用インストーラー（keenchat-windows.exe）をダウンロードしています。実行すると自動で起動します。"
  },
  "pt": {
    "ios": "Perfil iOS iniciado. Abra no Safari do iPhone ou iPad para instalar ou escaneie o QR Code ao lado.",
    "android": "Baixando o instalador Android (keenchat-android.apk). Abra o arquivo concluído para instalar.",
    "macos": "Baixando o aplicativo macOS (keenchat-macos.zip). Extraia e mova o KeenChat.app para Aplicativos.",
    "windows": "Baixando o instalador Windows (keenchat-windows.exe). Execute para criar o atalho e abrir o console."
  }
}

const langKey = computed<LangKey>(() => {
  const code = (props.locale || 'zh-CN').toLowerCase().slice(0, 2)
  if (code === 'en' || code === 'es' || code === 'ja' || code === 'ko' || code === 'pt') {
    return code
  }
  return 'zh'
})

const copy = computed(() => downloadCopy[langKey.value])
const zh = computed(() => langKey.value === 'zh')
const mac = ref(/Mac/i.test(navigator.platform))
const ios = ref(/iPhone|iPad|iPod/.test(navigator.userAgent) || (mac.value && navigator.maxTouchPoints > 1))
const mobile = computed(() => ios.value ? 'iOS' : 'Android')
const desktop = computed(() => mac.value ? 'macOS' : 'Windows')
const files = {
  iOS: '/downloads/keenchat.mobileconfig',
  Android: '/downloads/keenchat-android.apk',
  macOS: '/downloads/keenchat-macos.zip',
  Windows: '/downloads/keenchat-windows.exe'
}
// Resolve metadata only. Always download from the same-origin paths above.
type PackageInfo = { version?: string; bytes?: number }
const release = ref<Partial<Record<'android'|'windows'|'macos', PackageInfo>>>({})
const controller = new AbortController()
onMounted(async () => {
  try {
    const response = await fetch('/downloads/release.json', { signal: controller.signal })
    if (response.ok) release.value = (await response.json()) ?? {}
  } catch {
    // The static download links also work on a cached or offline landing page.
  }
})
onUnmounted(() => controller.abort())

function packageInfo(os: 'android'|'windows'|'macos') {
  const info = release.value[os]
  if (!info) return ''
  const version = info.version ? ' · v' + info.version.replace(/^v/i, '') : ''
  const size = info.bytes ? ' · ' + (info.bytes / 1048576).toFixed(1) + ' MB' : ''
  return version + size
}

const qr = ref<HTMLDialogElement>()
const showLink = ref(false)
const copied = ref(false)
const downloadUrl = computed(() => new URL('/downloads/?lang=' + langKey.value, location.origin).href)
const webUrl = computed(() => '/console/?surface=agent&lang=' + langKey.value)
async function copyLink() {
  try {
    await navigator.clipboard.writeText(downloadUrl.value)
    copied.value = true
    setTimeout(() => { copied.value = false }, 2500)
  } catch {
    showLink.value = true
  }
}

const guide = computed(() => ios.value ? copy.value.iosSteps : copy.value.androidSteps)
const instructions = computed(() => {
  if (zh.value) return ios.value ? [
    '在 iPhone 上使用 Safari 下载 KeenChat 描述文件。',
    '打开「设置」中的「已下载描述文件」，核对来源和内容后确认安装。',
    '轻触 KeenChat 图标，使用工作台账号登录。'
  ] : [
    '在浏览器下载记录中找到 KeenChat 安装包。',
    '打开 APK，核对应用名称和来源，按系统提示安装。',
    '使用工作台账号登录，在系统设置中允许消息通知。'
  ]
  return [ios.value ? 'Safari · keenchat.mobileconfig' : 'keenchat-android.apk',
          ios.value ? 'iOS · KeenChat' : 'Android · KeenChat',copy.value.workspace]
})
const faq = computed(() => {
  const t = copy.value
  const h = hints[langKey.value]
  const [notify, login] = {
    zh:['在系统设置中允许 KeenChat 发送通知。使用网页版时，还需在浏览器的网站设置里允许通知。','两端都使用同一企业的坐席账号登录，即可查看该账号有权限的会话。'],
    en:['Allow notifications for KeenChat in device or browser settings.','Sign in with the same workspace account on both devices.'],
    es:['Permite las notificaciones en los ajustes del dispositivo o navegador.','Usa la misma cuenta de agente en ambos dispositivos.'],
    ja:['端末またはブラウザの設定で通知を許可します。','両方の端末で同じ担当者アカウントを使用します。'],
    ko:['기기나 브라우저 설정에서 알림을 허용하세요.','두 기기에서 같은 상담원 계정으로 로그인하세요.'],
    pt:['Permita notificações nas configurações do aparelho ou do navegador.','Use a mesma conta nos dois dispositivos.']
  }[langKey.value]
  return [
    [zh.value ? '找不到安装图标怎么办？' : t.desktop, zh.value ? '可以直接下载对应系统的安装包，或在浏览器中使用网页版。' : mac.value ? h.macos : h.windows],
    [zh.value ? ios.value ? '描述文件有什么作用？' : '下载完成后在哪里找安装包？' : mobile.value,
      zh.value ? ios.value ? '描述文件用于将 KeenChat 网页快捷方式添加到主屏幕。' : '打开浏览器下载记录或文件管理器中的下载目录，找到 keenchat-android.apk。' : ios.value ? h.ios : h.android],
    [t.notifications,notify],[t.account,login]
  ]
})
</script>

<template>
  <div class="downloads">
    <header>
      <div>
        <h1>KeenChat <span class="pc">{{ copy.title }}</span><span class="phone">{{ copy.mobile }}</span></h1>
        <p>{{ copy.subtitle }}</p>
      </div>
      <div class="pc quick-links">
        <button class="pill" aria-haspopup="dialog" @click="qr?.showModal()">
          <svg width="17" height="17" viewBox="0 0 18 18" fill="none" stroke="currentColor" stroke-width="2" aria-hidden="true"><path d="M1 1h6v6H1zm10 0h6v6h-6zM1 11h6v6H1zm9 1h3v-2m3 0v5h-4v2m5 0h1"/></svg>
          {{ copy.scan }}
        </button>
        <a class="pill" :href="webUrl"><span class="globe" aria-hidden="true"></span>{{ copy.web }}</a>
      </div>
    </header>
    <section class="phone mobile-install">
      <img class="phones" :src="'/website/kc-phones.webp'" alt="KeenChat" />
      <div class="kc-panel box">
        <div class="picker">
          <button v-for="os in (['iOS','Android'] as const)" :key="os" :aria-pressed="mobile === os" @click="ios = os === 'iOS'">
            <PlatformMark :name="os" />{{ os }}
          </button>
        </div>
        <a class="pill primary" :href="files[mobile]">{{ ios ? copy.ios : copy.android }}</a>
        <p class="meta">{{ ios ? (zh ? '使用 Safari 打开 · 添加至 iPhone 主屏幕' : 'Safari · iOS') : 'Android · APK' + packageInfo('android') }}</p>
        <a class="pill" :href="webUrl"><span class="globe" aria-hidden="true"></span>{{ copy.web }}</a>
        <div class="features">
          <span v-for="(label,i) in copy.features" :key="label"><img :src="'/website/'+['chat','tickets','knowledge'][i]+'.png'" alt="">{{ label }}</span>
        </div>
      </div>
    </section>
    <section class="kc-panel phone qr-mobile">
      <button class="qr-inline" aria-haspopup="dialog" @click="qr?.showModal()">
        <img :src="'/website/download-qr.svg'" width="132" height="132" alt="">
        <span><strong>{{ copy.scan }}</strong><small>{{ copy.qr }}</small></span>
      </button>
    </section>
    <section class="kc-panel box phone guide">
      <h2>{{ mobile }} {{ copy.guide }}</h2>
      <div class="step" v-for="(title,i) in guide" :key="title">
        <div class="illustration" aria-hidden="true"><div>
          <b><img v-if="i === 2" :src="'/website/favicon-64.png'" alt="">{{ ios ? ['Safari',zh ? '设置' : 'iOS','KeenChat'][i] : 'KeenChat' }}</b>
          <span>{{ i === 2 ? copy.workspace : ios ? ['.mobileconfig',zh ? '已下载描述文件' : 'KeenChat'][i] : ['APK',zh ? '安装' : 'Android'][i] }}</span>
        </div></div>
        <div><strong>{{ i+1 }}. {{ title }}</strong><p>{{ instructions[i] }}</p></div>
      </div>
    </section>
    <ProductPreview class="pc" :lang="langKey" />
    <section class="kc-panel box desktop">
      <h2>{{ copy.desktop }}</h2>
      <img class="phone laptop" :src="'/website/kc-laptop.webp'" loading="lazy" alt="KeenChat">
      <div class="picker">
        <button v-for="os in (['Windows','macOS'] as const)" :key="os" :aria-pressed="desktop === os" @click="mac = os === 'macOS'">
          <PlatformMark :name="os" />{{ os }}
        </button>
      </div>
      <ol class="pc">
        <li v-for="(step,i) in copy.desktopSteps" :key="step">{{ step }}
          <div v-if="i === 1" class="browser" aria-hidden="true"><i></i><div>chat.kitspry.com/console/<svg viewBox="0 0 24 24" width="23" height="23" fill="none" stroke="currentColor" stroke-width="1.7"><rect x="2" y="3" width="20" height="14" rx="3"/><path d="M12 6v7m-3-3 3 3 3-3m-3 7v4m-5 0h10"/></svg></div></div>
        </li>
      </ol>
      <a class="pill primary pc" :href="webUrl"><PlatformMark :name="desktop" />{{ copy.workspace }}</a>
      <a class="installer" :aria-label="desktop + (mac ? ' ZIP' : ' EXE')" :href="files[desktop]">{{ desktop }} · {{ mac ? 'ZIP' : 'EXE' }}{{ packageInfo(mac ? 'macos' : 'windows') }}</a>
      <button class="pill phone" aria-live="polite" @click="copyLink">{{ copied ? copy.copied : copy.copy }}</button>
      <input v-if="showLink" :aria-label="copy.copy" readonly :value="downloadUrl" @focus="($event.target as HTMLInputElement).select()" />
    </section>
    <section class="pc mobile-banner kc-panel box">
      <h2>{{ zh ? '手机端' : copy.mobile }}</h2>
      <p>{{ zh ? '外出时也能接收消息、回复访客。' : copy.subtitle }}</p>
      <div class="direct">
        <a v-for="os in (['iOS','Android'] as const)" :key="os" :href="files[os]"><PlatformMark :name="os" />{{ os }}</a>
      </div>
      <button class="qr-inline" aria-haspopup="dialog" @click="qr?.showModal()">
        <img :src="'/website/download-qr.svg'" width="132" height="132" alt="">
        <span><strong>{{ copy.scan }}</strong><small>{{ copy.qr }}</small></span>
      </button>
    </section>
    <section class="kc-panel box faq">
      <h2><img :src="'/website/chat.png'" width="26" height="26" alt="">{{ copy.faq }}</h2>
      <details v-for="([question,answer],i) in faq" :key="question" :class="i ? 'phone-faq' : 'pc'">
        <summary>{{ question }}</summary><p>{{ answer }}</p>
      </details>
    </section>
    <dialog ref="qr" :aria-label="copy.scan" @click.self="qr?.close()">
      <button :aria-label="copy.close" @click="qr?.close()">×</button>
      <strong>{{ copy.scan }}</strong>
      <img :src="'/website/download-qr.svg'" :alt="copy.scan">
      <p>KeenChat · iOS / Android</p>
    </dialog>
  </div>
</template>

<style scoped src="./downloads.css"></style>
