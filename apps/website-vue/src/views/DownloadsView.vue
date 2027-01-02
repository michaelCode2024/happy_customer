<script setup lang="ts">
import { computed } from 'vue'
import { KsDownloadHero, type KsDownloadButtonItem, type KsDownloadStepItem } from '@kitspry/ui'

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

interface DownloadsCopy {
  title: string
  subtitle: string
  iosLabel: string
  iosHint: string
  androidLabel: string
  androidHint: string
  macosLabel: string
  macosHint: string
  windowsLabel: string
  windowsHint: string
  qrCaption: string
  signatureTag: string
  updateText: string
  guideSectionTitle: string
  verifySectionTitle: string
  verifyVersionLabel: string
  verifyIntegrityLabel: string
  verifyUpdateLabel: string
  verifyNote: string
  defaultDownloadHint: string
  steps: KsDownloadStepItem[]
}

const COPY_DICT: Record<LangKey, DownloadsCopy> = {
  zh: {
    title: 'KeenChat 全端坐席工作台 · 随时响应全球客户',
    subtitle: '原生支持 iOS、Android、macOS 与 Windows，消息推送、快捷话术与 AI 辅助全端实时同步',
    iosLabel: 'iOS 客户端',
    iosHint: '已开始获取 iOS 安装配置，请在 iPhone / iPad Safari 中打开完成安装，或用手机扫描右侧二维码直达。',
    androidLabel: 'Android 下载',
    androidHint: '正在下载 Android 客户端安装包（keenchat-android.apk），下载完成后点击即可安装。',
    macosLabel: 'macOS 桌面端',
    macosHint: '正在下载 macOS 桌面端应用包（keenchat-macos.zip），解压后将 KeenChat 拖入应用程序即可启动。',
    windowsLabel: 'Windows 桌面端',
    windowsHint: '正在下载 Windows 桌面端安装程序（keenchat-windows.exe），运行后自动生成桌面图标并启动工作台。',
    qrCaption: '手机扫码直装坐席端',
    signatureTag: '官方数字签名已校验',
    updateText: '支持后台静默极速升级',
    guideSectionTitle: '三步极速安装指引',
    verifySectionTitle: '官方发行校验与版本保障',
    verifyVersionLabel: '最新正式版本',
    verifyIntegrityLabel: '安装包完整性',
    verifyUpdateLabel: '增量自动更新',
    verifyNote: '通过官方渠道获取正版签名客户端，支持手机与桌面多端配置无缝漫游。',
    defaultDownloadHint: '已开始下载官方客户端安装包，请留意浏览器下载列表。',
    steps: [
      {
        title: '01 选择对应端',
        desc: '根据当前设备系统选择手机或桌面安装包，一键获取官方正版客户端。',
        badge: '极速分发',
        glyph: 'layers',
        tone: 'indigo'
      },
      {
        title: '02 一键信任安装',
        desc: '按系统引导完成安全授权与快速部署，免去繁琐环境配置。',
        badge: '安全合规',
        glyph: 'shield',
        tone: 'emerald'
      },
      {
        title: '03 统一账号登录',
        desc: '登录统一账号即刻同步全部项目空间、消息通知与工作台配置。',
        badge: '多端同步',
        glyph: 'key',
        tone: 'sky'
      }
    ]
  },
  en: {
    title: 'KeenChat Multi-Platform Workbench · Respond Anywhere',
    subtitle: 'Available on iOS, Android, macOS, and Windows with real-time notifications, canned replies, and AI copilot sync.',
    iosLabel: 'iOS Client',
    iosHint: 'iOS configuration profile started. Open it in Safari on iPhone or iPad to install, or scan the QR code.',
    androidLabel: 'Android APK',
    androidHint: 'Downloading KeenChat for Android (keenchat-android.apk). Open the package once completed to install.',
    macosLabel: 'macOS Desktop',
    macosHint: 'Downloading KeenChat for macOS (keenchat-macos.zip). Unzip and move KeenChat.app to Applications.',
    windowsLabel: 'Windows Desktop',
    windowsHint: 'Downloading KeenChat for Windows (keenchat-windows.exe). Run the installer to launch the desktop workbench.',
    qrCaption: 'Scan on Mobile',
    signatureTag: 'Official Signature Verified',
    updateText: 'Background Auto-Update',
    guideSectionTitle: '3-Step Quick Setup',
    verifySectionTitle: 'Release Verification & Security',
    verifyVersionLabel: 'Latest Stable Release',
    verifyIntegrityLabel: 'Package Integrity',
    verifyUpdateLabel: 'Delta Auto-Update',
    verifyNote: 'Official signed builds keep workspace sessions, inboxes, and notification preferences synced across devices.',
    defaultDownloadHint: 'Download started. Please check your browser download bar.',
    steps: [
      {
        title: '01 Pick Your Platform',
        desc: 'Choose the installer matching your mobile or desktop operating system.',
        badge: 'Fast Delivery',
        glyph: 'layers',
        tone: 'indigo'
      },
      {
        title: '02 One-Step Install',
        desc: 'Follow the standard system prompt to complete installation with zero extra setup.',
        badge: 'Verified Safe',
        glyph: 'shield',
        tone: 'emerald'
      },
      {
        title: '03 Sign In & Sync',
        desc: 'Sign in with your workspace account or Google SSO to sync live conversations immediately.',
        badge: 'Cloud Sync',
        glyph: 'key',
        tone: 'sky'
      }
    ]
  },
  es: {
    title: 'Consola KeenChat Multiplataforma · Atiende desde Cualquier Lugar',
    subtitle: 'Disponible para iOS, Android, macOS y Windows con alertas en vivo, respuestas rápidas y copiloto IA sincronizado.',
    iosLabel: 'Cliente iOS',
    iosHint: 'Descargando perfil de iOS. Ábrelo en Safari desde tu iPhone o iPad para instalarlo o escanea el código QR.',
    androidLabel: 'Descargar Android',
    androidHint: 'Descargando el instalador para Android (keenchat-android.apk). Ábrelo al finalizar para instalar.',
    macosLabel: 'Escritorio macOS',
    macosHint: 'Descargando KeenChat para macOS (keenchat-macos.zip). Descomprime y mueve KeenChat.app a Aplicaciones.',
    windowsLabel: 'Escritorio Windows',
    windowsHint: 'Descargando KeenChat para Windows (keenchat-windows.exe). Ejecútalo para abrir la consola de escritorio.',
    qrCaption: 'Escanear en móvil',
    signatureTag: 'Firma Oficial Verificada',
    updateText: 'Actualización automática',
    guideSectionTitle: 'Instalación Rápida en 3 Pasos',
    verifySectionTitle: 'Verificación de Versión Oficial',
    verifyVersionLabel: 'Última Versión Estable',
    verifyIntegrityLabel: 'Integridad del Paquete',
    verifyUpdateLabel: 'Actualización Incremental',
    verifyNote: 'Obtén el cliente oficial verificado con sincronización continua entre móvil y escritorio.',
    defaultDownloadHint: 'Descarga iniciada. Revisa la lista de descargas de tu navegador.',
    steps: [
      {
        title: '01 Elige tu Sistema',
        desc: 'Selecciona el paquete correspondiente a tu teléfono u ordenador.',
        badge: 'Entrega Rápida',
        glyph: 'layers',
        tone: 'indigo'
      },
      {
        title: '02 Instalación Directa',
        desc: 'Completa la instalación guiada del sistema sin configuraciones complejas.',
        badge: 'Seguro',
        glyph: 'shield',
        tone: 'emerald'
      },
      {
        title: '03 Inicia Sesión',
        desc: 'Accede con tu cuenta unificada para sincronizar bandejas, alertas y ajustes.',
        badge: 'Sincronizado',
        glyph: 'key',
        tone: 'sky'
      }
    ]
  },
  ja: {
    title: 'KeenChat マルチデバイス対応ワークベンチ',
    subtitle: 'iOS・Android・macOS・Windows に対応。通知、定型返信、AI アシストを全端末でリアルタイム同期',
    iosLabel: 'iOS クライアント',
    iosHint: 'iOS 構成プロファイルを取得しました。iPhone / iPad の Safari で開いてインストールしてください。',
    androidLabel: 'Android ダウンロード',
    androidHint: 'Android 用インストーラー（keenchat-android.apk）のダウンロードを開始しました。',
    macosLabel: 'macOS デスクトップ',
    macosHint: 'macOS 用アプリ（keenchat-macos.zip）をダウンロードしています。展開してアプリケーションへ移動してください。',
    windowsLabel: 'Windows デスクトップ',
    windowsHint: 'Windows 用インストーラー（keenchat-windows.exe）をダウンロードしています。実行すると自動で起動します。',
    qrCaption: 'スマホでQR読取',
    signatureTag: '公式デジタル署名検証済',
    updateText: 'バックグラウンド自動更新',
    guideSectionTitle: 'かんたん 3 ステップ導入ガイド',
    verifySectionTitle: '公式リリース検証とバージョン保証',
    verifyVersionLabel: '最新正式バージョン',
    verifyIntegrityLabel: 'パッケージ完全性',
    verifyUpdateLabel: '差分自動アップデート',
    verifyNote: '公式署名済みクライアントにより、スマートフォンと PC 間でワークスペース設定をシームレスに同期します。',
    defaultDownloadHint: 'ダウンロードを開始しました。ブラウザのダウンロード一覧をご確認ください。',
    steps: [
      {
        title: '01 対応端末を選択',
        desc: 'お使いのスマートフォンまたは PC に合わせた公式パッケージを選択します。',
        badge: '高速配信',
        glyph: 'layers',
        tone: 'indigo'
      },
      {
        title: '02 ワンクリック導入',
        desc: 'システムの案内に従ってインストールするだけで面倒な環境構築は不要です。',
        badge: '安全準拠',
        glyph: 'shield',
        tone: 'emerald'
      },
      {
        title: '03 共通アカウントでログイン',
        desc: 'ログインすると全受信箱、通知、ワークスペース設定が即座に同期されます。',
        badge: 'マルチ端末同期',
        glyph: 'key',
        tone: 'sky'
      }
    ]
  },
  ko: {
    title: 'KeenChat 멀티 플랫폼 상담원 워크벤치',
    subtitle: 'iOS, Android, macOS, Windows 지원 · 실시간 알림, 빠른 답변, AI 보조 기능을 모든 기기에서 동기화',
    iosLabel: 'iOS 클라이언트',
    iosHint: 'iOS 설치 프로필 다운로드를 시작했습니다. iPhone / iPad Safari에서 열어 설치하거나 QR 코드를 스캔하세요.',
    androidLabel: 'Android 다운로드',
    androidHint: 'Android 설치 파일(keenchat-android.apk)을 다운로드합니다. 완료 후 파일을 열어 설치하세요.',
    macosLabel: 'macOS 데스크톱',
    macosHint: 'macOS 앱 패키지(keenchat-macos.zip)를 다운로드합니다. 압축 해제 후 응용 프로그램 폴더로 이동하세요.',
    windowsLabel: 'Windows 데스크톱',
    windowsHint: 'Windows 설치 프로그램(keenchat-windows.exe)을 다운로드합니다. 실행하면 바탕화면 아이콘 생성 후 바로 시작됩니다.',
    qrCaption: '모바일 QR 설치',
    signatureTag: '공식 디지털 서명 검증됨',
    updateText: '백그라운드 자동 업데이트',
    guideSectionTitle: '3단계 빠른 설치 안내',
    verifySectionTitle: '공식 배포 검증 및 버전 보증',
    verifyVersionLabel: '최신 정식 버전',
    verifyIntegrityLabel: '패키지 무결성',
    verifyUpdateLabel: '증분 자동 업데이트',
    verifyNote: '공식 서명된 클라이언트를 통해 모바일과 데스크톱 간 상담 환경을 끊김 없이 동기화합니다.',
    defaultDownloadHint: '다운로드가 시작되었습니다. 브라우저 다운로드 목록을 확인해 주세요.',
    steps: [
      {
        title: '01 기기 플랫폼 선택',
        desc: '현재 사용 중인 모바일 또는 데스크톱 운영체제에 맞는 설치 파일을 선택합니다.',
        badge: '고속 배포',
        glyph: 'layers',
        tone: 'indigo'
      },
      {
        title: '02 간편 설치 완료',
        desc: '시스템 안내에 따라 복잡한 환경 설정 없이 빠르게 설치를 마칩니다.',
        badge: '보안 검증',
        glyph: 'shield',
        tone: 'emerald'
      },
      {
        title: '03 통합 계정 로그인',
        desc: '계정에 로그인하면 모든 프로젝트 공간과 실시간 상담 알림이 즉시 동기화됩니다.',
        badge: '다중 기기 동기화',
        glyph: 'key',
        tone: 'sky'
      }
    ]
  },
  pt: {
    title: 'Console KeenChat Multiplataforma · Atenda em Qualquer Lugar',
    subtitle: 'Disponível para iOS, Android, macOS e Windows com notificações em tempo real, respostas rápidas e copiloto IA.',
    iosLabel: 'Cliente iOS',
    iosHint: 'Perfil iOS iniciado. Abra no Safari do iPhone ou iPad para instalar ou escaneie o QR Code ao lado.',
    androidLabel: 'Baixar Android',
    androidHint: 'Baixando o instalador Android (keenchat-android.apk). Abra o arquivo concluído para instalar.',
    macosLabel: 'Desktop macOS',
    macosHint: 'Baixando o aplicativo macOS (keenchat-macos.zip). Extraia e mova o KeenChat.app para Aplicativos.',
    windowsLabel: 'Desktop Windows',
    windowsHint: 'Baixando o instalador Windows (keenchat-windows.exe). Execute para criar o atalho e abrir o console.',
    qrCaption: 'Escaneie no celular',
    signatureTag: 'Assinatura Oficial Verificada',
    updateText: 'Atualização automática',
    guideSectionTitle: 'Instalação Rápida em 3 Passos',
    verifySectionTitle: 'Verificação Oficial e Garantia de Versão',
    verifyVersionLabel: 'Última Versão Estável',
    verifyIntegrityLabel: 'Integridade do Pacote',
    verifyUpdateLabel: 'Atualização Incremental',
    verifyNote: 'Obtenha o cliente oficial assinado com sincronização contínua entre dispositivos móveis e desktop.',
    defaultDownloadHint: 'Download iniciado. Verifique a barra de downloads do seu navegador.',
    steps: [
      {
        title: '01 Escolha a Plataforma',
        desc: 'Selecione o instalador correspondente ao sistema do seu celular ou computador.',
        badge: 'Entrega Rápida',
        glyph: 'layers',
        tone: 'indigo'
      },
      {
        title: '02 Instalação Simples',
        desc: 'Siga as instruções padrão do sistema para instalar sem configurações extras.',
        badge: 'Seguro',
        glyph: 'shield',
        tone: 'emerald'
      },
      {
        title: '03 Entre e Sincronize',
        desc: 'Faça login com sua conta unificada para sincronizar conversas e alertas na hora.',
        badge: 'Multi-Dispositivo',
        glyph: 'key',
        tone: 'sky'
      }
    ]
  }
}

const langKey = computed<LangKey>(() => {
  const code = (props.locale || 'zh-CN').toLowerCase().slice(0, 2)
  if (code === 'en' || code === 'es' || code === 'ja' || code === 'ko' || code === 'pt') {
    return code
  }
  return 'zh'
})

const copy = computed(() => COPY_DICT[langKey.value])

const platforms = computed<KsDownloadButtonItem[]>(() => [
  {
    platform: 'ios',
    label: copy.value.iosLabel,
    href: '/downloads/keenchat.mobileconfig',
    hint: copy.value.iosHint
  },
  {
    platform: 'android',
    label: copy.value.androidLabel,
    href: '/downloads/keenchat-android.apk',
    hint: copy.value.androidHint
  },
  {
    platform: 'macos',
    label: copy.value.macosLabel,
    href: '/downloads/keenchat-macos.zip',
    hint: copy.value.macosHint
  },
  {
    platform: 'windows',
    label: copy.value.windowsLabel,
    href: '/downloads/keenchat-windows.exe',
    hint: copy.value.windowsHint
  }
])
</script>

<template>
  <div class="kc-downloads-wrap">
    <KsDownloadHero
      :title="copy.title"
      :subtitle="copy.subtitle"
      brand-name="KeenChat"
      brand-logo="/website/favicon-64.png"
      :platforms="platforms"
      :qr-caption="copy.qrCaption"
      qr-seed="https://chat.kitspry.com/downloads/"
      version-text="v2.4.2 · 2027-01-02"
      :signature-tag="copy.signatureTag"
      :update-text="copy.updateText"
      :guide-section-title="copy.guideSectionTitle"
      :verify-section-title="copy.verifySectionTitle"
      :verify-version-label="copy.verifyVersionLabel"
      :verify-integrity-label="copy.verifyIntegrityLabel"
      :verify-update-label="copy.verifyUpdateLabel"
      :verify-note="copy.verifyNote"
      :default-download-hint="copy.defaultDownloadHint"
      :steps="copy.steps"
    />
  </div>
</template>

<style scoped>
.kc-downloads-wrap {
  padding: 20px 0 40px;
}
</style>
