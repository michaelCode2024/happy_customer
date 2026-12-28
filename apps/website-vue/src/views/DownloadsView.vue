<script setup lang="ts">
import { KsDownloadHero } from '@kitspry/ui'

/**
 * KeenChat 全端客户端下载页视图，复用统一客户端下载母版组件。
 */
const platforms = [
  { platform: 'ios' as const, label: 'iOS 客户端', href: '/downloads/keenchat.mobileconfig' },
  { platform: 'android' as const, label: 'Android 下载', href: '/downloads/keenchat-android.apk' },
  { platform: 'macos' as const, label: 'macOS 桌面端', href: '/downloads/keenchat-macos.dmg' },
  { platform: 'windows' as const, label: 'Windows 桌面端', href: '/downloads/keenchat-windows.exe' }
]
</script>

<template>
  <div class="kc-downloads-wrap">
    <KsDownloadHero
      title="KeenChat 全端坐席工作台 · 随时响应全球客户"
      subtitle="原生支持 iOS、Android、macOS 与 Windows，消息推送、快捷话术与 AI 辅助全端实时同步"
      brand-name="KeenChat"
      brand-logo="/website/favicon-64.png"
      :platforms="platforms"
      qr-caption="手机扫码直装坐席端"
      qr-seed="https://chat.kitspry.com/downloads/"
      version-text="v2.4.0 · 2026-12-28"
      signature-tag="官方数字签名已校验"
      update-text="支持后台静默极速升级"
    />
  </div>
</template>

<style scoped>
.kc-downloads-wrap {
  padding: 20px 0 40px;
}
</style>
