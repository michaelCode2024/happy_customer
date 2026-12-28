<script setup lang="ts">
import { computed, ref } from 'vue'
import {
  KsButton,
  KsCard,
  KsIconTray,
  KsPricingCheckout
} from '@kitspry/ui'

/**
 * KeenChat 商业官网首页视图，展示核心能力与方案 A 左三档定价 + 右侧悬浮收银台。
 */
const props = defineProps<{
  locale: string
}>()

const emit = defineEmits<{
  (e: 'navigate', key: string): void
}>()

const checkoutSubmitting = ref(false)

const plans = computed(() => [
  {
    key: 'monthly',
    name: '月付标准版',
    desc: '适合初创与跨境小团队快速上线 AI 接待',
    monthlyUsd: 29,
    yearlyUsd: 299,
    monthlyCny: 210,
    yearlyCny: 2180,
    features: [
      '7 天全功能免费试用，零门槛验证转化',
      'AI 知识库智能检索与多语种自动互译',
      '无限访客会话与 Web / H5 挂件嵌入',
      'Telegram 通知直连与工单流转'
    ],
    ctaText: '选择月付标准版'
  },
  {
    key: 'annual',
    name: '云托管企业版',
    desc: '主力热销方案，不限坐席与多品牌独立入口',
    monthlyUsd: 29,
    yearlyUsd: 299,
    monthlyCny: 210,
    yearlyCny: 2180,
    popular: true,
    features: [
      '不限坐席数量，支持多品牌独立渠道收件箱',
      '访客足迹与实时输入透视 + 斜杠快捷话术',
      '全量开放 API 与 Webhook 实时事件推送',
      '含正式电子发票与优先技术响应'
    ],
    ctaText: '选择云托管企业版'
  },
  {
    key: 'private',
    name: '私有服务器容器版',
    desc: '100% 数据自持，交付加密容器至客户自有主机',
    monthlyUsd: 149,
    yearlyUsd: 1499,
    monthlyCny: 1080,
    yearlyCny: 10880,
    features: [
      '自有服务器独立部署，聊天记录 100% 本地闭环',
      '全套坐席工作台与多端客户端白标定制',
      '独立数据库连接与自定义域名证书签发',
      '含年度版本升级与架构交付支持'
    ],
    ctaText: '选择私有容器版'
  }
])

const capabilities = [
  {
    title: '一行代码秒级嵌入',
    desc: '轻量挂件脚本支持异步加载与 ETag 缓存，原生适配官网、H5 与 WordPress 站点。',
    glyph: 'code' as const,
    tone: 'indigo' as const
  },
  {
    title: 'AI 知识库与人工无缝接力',
    desc: '自动抓取网站文档构建向量知识库，低置信度问题一键转交在线人工坐席。',
    glyph: 'sparkles' as const,
    tone: 'purple' as const
  },
  {
    title: '多语种实时双向互译',
    desc: '坐席使用母语回复，访客端自动呈现英语、西班牙语、日语、韩语、葡萄牙语等界面。',
    glyph: 'globe' as const,
    tone: 'blue' as const
  },
  {
    title: '多链稳定币与快捷卡自动开通',
    desc: '接入星汇多链收银与快捷卡通道，支付确认后 3 秒内自动开通租户额度。',
    glyph: 'wallet' as const,
    tone: 'emerald' as const
  }
]

function goToRegister() {
  window.location.href = '/console/?surface=agent&mode=register'
}

/** 将用户在收银台选择的套餐与支付渠道直接透传至控制台注册开通页。 */
function handleCheckoutSubmit(payload: {
  itemKey: string
  channel: string
}) {
  checkoutSubmitting.value = true
  const lang = props.locale.split('-')[0] || 'zh'
  const url =
    `/console/?surface=agent&mode=register` +
    `&plan=${encodeURIComponent(payload.itemKey)}` +
    `&pay=${encodeURIComponent(payload.channel)}` +
    `&lang=${encodeURIComponent(lang)}`
  window.location.href = url
}
</script>

<template>
  <div class="kc-home">
    <section class="kc-hero">
      <div class="kc-hero-badge">
        <span class="kc-kicker">KeenChat Cloud · 6 语种智能客服</span>
      </div>
      <h1 class="kc-hero-title">
        让每一次访客咨询，都在 <span class="kc-gradient-text">3 秒内获得专业回应</span>
      </h1>
      <p class="kc-hero-sub">
        融合 AI 知识库自动接待、多语种实时互译、多端坐席工作台与私有化容器交付，帮助跨境团队用更低成本承接全球咨询。
      </p>
      <div class="kc-hero-actions">
        <KsButton variant="primary" size="lg" @click="goToRegister">
          免费注册体验 7 天
        </KsButton>
        <KsButton variant="secondary" size="lg" @click="emit('navigate', 'docs')">
          查看开放接口文档
        </KsButton>
        <KsButton variant="ghost" size="lg" @click="emit('navigate', 'downloads')">
          下载全端客户端
        </KsButton>
      </div>
    </section>

    <section class="kc-cap-grid">
      <KsCard v-for="item in capabilities" :key="item.title" class="kc-cap-card" padding="md">
        <div class="kc-cap-head">
          <KsIconTray :glyph="item.glyph" :tone="item.tone" :size="40" />
          <h3>{{ item.title }}</h3>
        </div>
        <p class="kc-cap-desc">{{ item.desc }}</p>
      </KsCard>
    </section>

    <!-- 全端坐席工作台与开放接口实景双图展示区 -->
    <section class="kc-showcase-section">
      <div class="kc-sec-head">
        <span class="kc-eyebrow">PRODUCT SHOWCASE</span>
        <h2>真实工作台与开放生态一览</h2>
      </div>
      <div class="kc-showcase-grid">
        <article class="kc-showcase-card">
          <div class="kc-showcase-media">
            <img
              :src="'/website/showcase/agent-console.jpg'"
              alt="KeenChat 多语种智能客服坐席工作台实景"
              loading="lazy"
            />
          </div>
          <div class="kc-showcase-body">
            <h3>多语种 AI 坐席工作台</h3>
            <p>整合访客实时输入透视、AI 知识库智能推荐、6 语种双向自动互译与工单流转，让客服团队高效承接全球咨询。</p>
          </div>
        </article>
        <article class="kc-showcase-card">
          <div class="kc-showcase-media">
            <img
              :src="'/website/showcase/developer-docs.jpg'"
              alt="KeenChat 全屏三栏开发者开放接口文档"
              loading="lazy"
            />
          </div>
          <div class="kc-showcase-body">
            <h3>一行代码嵌入与全量开放接口</h3>
            <p>提供完整 REST API、Webhook 实时事件推送、WordPress 插件与客户端分发方案，轻松融入现有业务系统。</p>
          </div>
        </article>
      </div>
    </section>

    <section id="pricing" class="kc-pricing-section">
      <KsPricingCheckout
        heading="透明商业订阅方案 · 支付即开"
        subheading="全档位支持多链稳定币与 Apple Pay / Google Pay，确认后 3 秒内自动开通对应额度"
        :locale="locale"
        :plans="plans"
        :trial-pack="null"
        :addon-pack="null"
        default-plan-key="annual"
        default-cycle="yearly"
        :loading="checkoutSubmitting"
        @submit="handleCheckoutSubmit"
      />
    </section>
  </div>
</template>

<style scoped>
.kc-home {
  display: flex;
  flex-direction: column;
  gap: 40px;
  padding: 20px 0 56px;
}

.kc-hero {
  text-align: center;
  padding: 52px 32px 48px;
  border-radius: 24px;
  border: 1px solid #e2e7ff;
  background-color: #ffffff;
  background-image:
    radial-gradient(at 10% 12%, rgba(99, 91, 255, 0.16) 0px, transparent 55%),
    radial-gradient(at 88% 8%, rgba(0, 212, 255, 0.18) 0px, transparent 50%),
    radial-gradient(at 52% 40%, rgba(121, 40, 202, 0.12) 0px, transparent 55%),
    radial-gradient(at 95% 45%, rgba(255, 94, 126, 0.12) 0px, transparent 50%),
    radial-gradient(at 15% 75%, rgba(0, 212, 255, 0.1) 0px, transparent 50%);
  box-shadow: 0 18px 42px -18px rgba(19, 27, 46, 0.08);
}

.kc-hero-badge {
  margin-bottom: 16px;
}

.kc-kicker {
  display: inline-flex;
  align-items: center;
  gap: 8px;
  padding: 6px 14px;
  border-radius: 999px;
  background: rgba(238, 240, 255, 0.92);
  border: 1px solid #e2e7ff;
  color: #5347ee;
  font-size: 12.5px;
  font-weight: 700;
  letter-spacing: 0.02em;
}

.kc-hero-title {
  margin: 0 auto 16px;
  max-width: 860px;
  font-size: clamp(28px, 3.8vw, 44px);
  line-height: 1.2;
  font-weight: 800;
  color: #131b2e;
  letter-spacing: -0.025em;
  text-wrap: balance;
}

.kc-gradient-text {
  background: linear-gradient(135deg, #635bff 0%, #7928ca 60%, #00d4ff 100%);
  -webkit-background-clip: text;
  -webkit-text-fill-color: transparent;
}

.kc-hero-sub {
  margin: 0 auto 28px;
  max-width: 680px;
  font-size: 16px;
  line-height: 1.75;
  color: #4a5568;
}

.kc-hero-actions {
  display: flex;
  flex-wrap: wrap;
  justify-content: center;
  gap: 12px;
}

.kc-cap-grid {
  display: grid;
  grid-template-columns: repeat(4, minmax(0, 1fr));
  gap: 18px;
}

.kc-cap-card {
  transition: transform 0.2s ease, box-shadow 0.2s ease;
  box-shadow: 0 12px 32px -12px rgba(19, 27, 46, 0.06);
}

.kc-cap-card:hover {
  transform: translateY(-2px);
  box-shadow: 0 18px 40px -12px rgba(99, 91, 255, 0.14);
}

@media (max-width: 1080px) {
  .kc-cap-grid {
    grid-template-columns: repeat(2, minmax(0, 1fr));
  }
}

@media (max-width: 640px) {
  .kc-cap-grid {
    grid-template-columns: 1fr;
  }
}

.kc-cap-head {
  display: flex;
  align-items: center;
  gap: 12px;
  margin-bottom: 10px;
  min-width: 0;
}

.kc-cap-head :deep(.ks-icon-tray) {
  width: 40px !important;
  height: 40px !important;
  min-width: 40px;
  max-width: 40px;
  border-radius: 12px !important;
  flex: 0 0 40px;
}

.kc-cap-head :deep(.ks-icon-tray__svg) {
  width: 24px !important;
  height: 24px !important;
}

.kc-cap-head h3 {
  margin: 0;
  font-size: 16px;
  font-weight: 700;
  color: #131b2e;
  line-height: 1.35;
  min-width: 0;
  flex: 1;
}

.kc-cap-desc {
  margin: 0;
  font-size: 13.5px;
  line-height: 1.65;
  color: #64748b;
}

.kc-pricing-section {
  width: 100%;
}

/** 实景双图展示区与悬停微动效 */
.kc-sec-head {
  margin-bottom: 20px;
}

.kc-eyebrow {
  display: inline-block;
  font-size: 12px;
  font-weight: 700;
  letter-spacing: 0.08em;
  color: #635bff;
  margin-bottom: 6px;
}

.kc-sec-head h2 {
  margin: 0;
  font-size: clamp(22px, 2.4vw, 28px);
  font-weight: 800;
  color: #131b2e;
  letter-spacing: -0.02em;
}

.kc-showcase-grid {
  display: grid;
  grid-template-columns: repeat(2, minmax(0, 1fr));
  gap: 22px;
}

@media (max-width: 860px) {
  .kc-showcase-grid {
    grid-template-columns: 1fr;
  }
}

.kc-showcase-card {
  background: #ffffff;
  border: 1px solid #e2e7ff;
  border-radius: 18px;
  overflow: hidden;
  box-shadow: 0 14px 36px -16px rgba(19, 27, 46, 0.08);
  transition: transform 0.2s ease, box-shadow 0.2s ease;
}

.kc-showcase-card:hover {
  transform: translateY(-2px);
  box-shadow: 0 20px 44px -14px rgba(99, 91, 255, 0.16);
}

.kc-showcase-media {
  aspect-ratio: 16 / 9;
  overflow: hidden;
  background: #f4f2ff;
  border-bottom: 1px solid #eef0ff;
}

.kc-showcase-media img {
  width: 100%;
  height: 100%;
  object-fit: cover;
  display: block;
  transition: transform 0.3s ease;
}

.kc-showcase-card:hover .kc-showcase-media img {
  transform: scale(1.02);
}

.kc-showcase-body {
  padding: 20px 22px 22px;
}

.kc-showcase-body h3 {
  margin: 0 0 8px;
  font-size: 17px;
  font-weight: 700;
  color: #131b2e;
}

.kc-showcase-body p {
  margin: 0;
  font-size: 13.5px;
  line-height: 1.68;
  color: #64748b;
}
</style>
