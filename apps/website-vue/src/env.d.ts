/// <reference types="vite/client" />

declare module '@kitspry/ui' {
  export const KsButton: any
  export const KsCard: any
  export const KsDownloadHero: any
  export const KsIcon: any
  export const KsIconTray: any
  export const KsLocaleSelect: any
  export const KsPayCheckout: any
  export const KsPricingCheckout: any
  export const KsSiteShell: any
  export const KsTag: any
  export const formatLocalizedPrice: (usdAmount: number, lang?: string) => string
  export const buildScannableQrSvg: (text: string) => string
  export const ksToast: any
  export type KsPricingSubmitPayload = any
  export type KsDownloadPlatform = 'ios' | 'android' | 'macos' | 'windows'
  export interface KsDownloadButtonItem {
    platform: KsDownloadPlatform
    label: string
    href?: string
    hint?: string
  }
  export interface KsDownloadStepItem {
    title: string
    desc: string
    badge: string
    glyph: string
    tone: string
  }
  const mod: any
  export default mod
}
