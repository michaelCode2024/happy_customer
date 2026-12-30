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

const lang = computed(() => {
  const base = (props.locale || 'zh-CN').toLowerCase().split('-')[0]
  if (base === 'en' || base === 'es' || base === 'ja' || base === 'ko' || base === 'pt') return base
  return 'zh'
})

const homeCopy = computed(() => {
  const dict = {
    zh: {
      kicker: 'KeenChat Cloud · 6 语种智能客服',
      heroPre: '让每一次访客咨询，都在 ',
      heroHl: '3 秒内获得专业回应',
      heroSub: '融合 AI 知识库自动接待、多语种实时互译、多端坐席工作台与私有化容器交付，帮助跨境团队用更低成本承接全球咨询。',
      ctaTrial: '免费注册体验 7 天',
      ctaDocs: '查看开放接口文档',
      ctaDl: '下载全端客户端',
      caps: [
        { title: '一行代码秒级嵌入', desc: '轻量挂件脚本支持异步加载与 ETag 缓存，原生适配官网、H5 与 WordPress 站点。', glyph: 'code' as const, tone: 'indigo' as const },
        { title: 'AI 知识库与人工无缝接力', desc: '自动抓取网站文档构建向量知识库，低置信度问题一键转交在线人工坐席。', glyph: 'sparkles' as const, tone: 'purple' as const },
        { title: '多语种实时双向互译', desc: '坐席使用母语回复，访客端自动呈现英语、西班牙语、日语、韩语、葡萄牙语等界面。', glyph: 'globe' as const, tone: 'blue' as const },
        { title: '多链稳定币与快捷卡自动开通', desc: '接入星汇多链收银与快捷卡通道，支付确认后 3 秒内自动开通租户额度。', glyph: 'wallet' as const, tone: 'emerald' as const }
      ],
      showTitle: '真实工作台与开放生态一览',
      show1Title: '多语种 AI 坐席工作台',
      show1Desc: '整合访客实时输入透视、AI 知识库智能推荐、6 语种双向自动互译与工单流转，让客服团队高效承接全球咨询。',
      show2Title: '一行代码嵌入与全量开放接口',
      show2Desc: '提供完整 REST API、Webhook 实时事件推送、WordPress 插件与客户端分发方案，轻松融入现有业务系统。',
      pricingHeading: '透明商业订阅方案 · 支付即开',
      pricingSub: '全档位支持多链稳定币与 Apple Pay / Google Pay，确认后 3 秒内自动开通对应额度',
      plans: [
        {
          key: 'monthly',
          name: '月付标准版',
          desc: '适合初创与跨境小团队快速上线 AI 接待',
          monthlyUsd: 29,
          yearlyUsd: 299,
          features: ['7 天全功能免费试用，零门槛验证转化', 'AI 知识库智能检索与多语种自动互译', '无限访客会话与 Web / H5 挂件嵌入', 'Telegram 通知直连与工单流转'],
          ctaText: '选择月付标准版'
        },
        {
          key: 'annual',
          name: '云托管企业版',
          desc: '主力热销方案，不限坐席与多品牌独立入口',
          monthlyUsd: 29,
          yearlyUsd: 299,
          popular: true,
          features: ['不限坐席数量，支持多品牌独立渠道收件箱', '访客足迹与实时输入透视 + 斜杠快捷话术', '全量开放 API 与 Webhook 实时事件推送', '含正式电子发票与优先技术响应'],
          ctaText: '选择云托管企业版'
        },
        {
          key: 'private',
          name: '私有服务器容器版',
          desc: '100% 数据自持，交付加密容器至客户自有主机',
          monthlyUsd: 149,
          yearlyUsd: 1499,
          features: ['自有服务器独立部署，聊天记录 100% 本地闭环', '全套坐席工作台与多端客户端白标定制', '独立数据库连接与自定义域名证书签发', '含年度版本升级与架构交付支持'],
          ctaText: '选择私有容器版'
        }
      ]
    },
    en: {
      kicker: 'KeenChat Cloud · 6-Language AI Support',
      heroPre: 'Answer every visitor inquiry in ',
      heroHl: 'under 3 seconds with AI',
      heroSub: 'Combine AI knowledge-base auto-replies, real-time multilingual translation, multi-platform agent consoles, and private container deployment.',
      ctaTrial: 'Start 7-Day Free Trial',
      ctaDocs: 'View Open API Docs',
      ctaDl: 'Download Client Apps',
      caps: [
        { title: 'One-Line Embed', desc: 'Lightweight async widget with ETag caching, ready for websites, H5, and WordPress.', glyph: 'code' as const, tone: 'indigo' as const },
        { title: 'AI + Human Handoff', desc: 'Automatically index site docs for AI answers and escalate low-confidence queries to live agents.', glyph: 'sparkles' as const, tone: 'purple' as const },
        { title: 'Real-Time Translation', desc: 'Agents reply in their native language while visitors read in English, Spanish, Japanese, Korean, or Portuguese.', glyph: 'globe' as const, tone: 'blue' as const },
        { title: 'Instant Auto Activation', desc: 'Multi-chain stablecoin and Apple Pay / Google Pay checkout activates tenant quotas in 3 seconds.', glyph: 'wallet' as const, tone: 'emerald' as const }
      ],
      showTitle: 'Live Agent Console & Developer Ecosystem',
      show1Title: 'Multilingual AI Agent Console',
      show1Desc: 'Unifies live typing preview, AI knowledge suggestions, 6-language translation, and ticket workflows.',
      show2Title: 'One-Line Embed & Full REST API',
      show2Desc: 'Includes full REST APIs, real-time webhooks, WordPress plugin, and desktop/mobile client apps.',
      pricingHeading: 'Transparent Plans · Instant Activation',
      pricingSub: 'Supports multi-chain stablecoins and Apple Pay / Google Pay with 3-second automated provisioning',
      plans: [
        {
          key: 'monthly',
          name: 'Monthly Starter',
          desc: 'Ideal for startups and small global teams launching AI support',
          monthlyUsd: 29,
          yearlyUsd: 299,
          features: ['7-day full-featured free trial included', 'AI knowledge search & real-time translation', 'Unlimited visitor chats & Web/H5 widget embed', 'Telegram alerts & ticket workflow'],
          ctaText: 'Choose Starter'
        },
        {
          key: 'annual',
          name: 'Cloud Growth',
          desc: 'Most popular plan with unlimited seats and multi-brand inboxes',
          monthlyUsd: 29,
          yearlyUsd: 299,
          popular: true,
          features: ['Unlimited agent seats & multi-brand inboxes', 'Live typing preview & slash canned replies', 'Full Open API & real-time Webhook events', 'Electronic invoices & priority technical support'],
          ctaText: 'Choose Cloud Growth'
        },
        {
          key: 'private',
          name: 'Private Self-Hosted',
          desc: '100% data ownership delivered on your own server',
          monthlyUsd: 149,
          yearlyUsd: 1499,
          features: ['Dedicated server deployment with full local data ownership', 'White-label agent console & multi-platform clients', 'Dedicated database & custom domain TLS certificates', 'Annual upgrades & architecture delivery support'],
          ctaText: 'Choose Private'
        }
      ]
    },
    es: {
      kicker: 'KeenChat Cloud · Soporte IA en 6 Idiomas',
      heroPre: 'Responde a cada visitante en ',
      heroHl: 'menos de 3 segundos con IA',
      heroSub: 'Une respuestas automáticas con base de conocimiento IA, traducción multilingüe en tiempo real y despliegue privado.',
      ctaTrial: 'Prueba Gratis 7 Días',
      ctaDocs: 'Ver Docs API',
      ctaDl: 'Descargar Apps',
      caps: [
        { title: 'Integración en 1 Línea', desc: 'Widget ligero asíncrono listo para sitios web, H5 y WordPress.', glyph: 'code' as const, tone: 'indigo' as const },
        { title: 'IA + Agente Humano', desc: 'Indexa tu documentación y escala consultas complejas al equipo en vivo.', glyph: 'sparkles' as const, tone: 'purple' as const },
        { title: 'Traducción en Vivo', desc: 'Los agentes responden en su idioma y los visitantes leen en 6 idiomas.', glyph: 'globe' as const, tone: 'blue' as const },
        { title: 'Activación Instantánea', desc: 'Pago con USDT/USDC o Apple Pay / Google Pay con activación en 3 segundos.', glyph: 'wallet' as const, tone: 'emerald' as const }
      ],
      showTitle: 'Consola de Agentes y Ecosistema API',
      show1Title: 'Consola Multilingüe con IA',
      show1Desc: 'Vista previa de escritura, sugerencias IA, traducción en 6 idiomas y gestión de tickets.',
      show2Title: 'Embed en 1 Línea y API REST',
      show2Desc: 'API REST completa, Webhooks en tiempo real, plugin WordPress y apps cliente.',
      pricingHeading: 'Planes Transparentes · Activación Inmediata',
      pricingSub: 'Pago con stablecoins multicadena y Apple Pay / Google Pay con activación en 3 segundos',
      plans: [
        { key: 'monthly', name: 'Mensual Starter', desc: 'Ideal para startups y equipos pequeños', monthlyUsd: 29, yearlyUsd: 299, features: ['Prueba gratuita completa de 7 días', 'Base de conocimiento IA y traducción', 'Chats ilimitados y widget Web/H5', 'Alertas en Telegram y tickets'], ctaText: 'Elegir Starter' },
        { key: 'annual', name: 'Cloud Growth', desc: 'Asientos ilimitados y múltiples marcas', monthlyUsd: 29, yearlyUsd: 299, popular: true, features: ['Asientos ilimitados y bandejas multimarca', 'Vista previa en vivo y respuestas rápidas', 'API abierta completa y Webhooks', 'Factura electrónica y soporte prioritario'], ctaText: 'Elegir Growth' },
        { key: 'private', name: 'Privado Autoalojado', desc: '100% control de datos en tu servidor', monthlyUsd: 149, yearlyUsd: 1499, features: ['Despliegue en servidor propio 100% local', 'Marca blanca en consola y clientes', 'Base de datos dedicada y dominio propio', 'Actualizaciones anuales y soporte'], ctaText: 'Elegir Privado' }
      ]
    },
    ja: {
      kicker: 'KeenChat Cloud · 6言語 AI カスタマーサポート',
      heroPre: 'すべての問い合わせに ',
      heroHl: '3 秒以内で的確に応答',
      heroSub: 'AI ナレッジ自動応答、6言語リアルタイム翻訳、マルチプラットフォーム対応コンソールとプライベート構築を一元提供。',
      ctaTrial: '7日間無料で試す',
      ctaDocs: 'API ドキュメント',
      ctaDl: 'アプリをダウンロード',
      caps: [
        { title: '1行コードで即時導入', desc: '軽量非同期ウィジェットで公式サイト・H5・WordPress に対応。', glyph: 'code' as const, tone: 'indigo' as const },
        { title: 'AI と有人対応の連携', desc: 'サイト文書を自動学習し、複雑な問い合わせは有人オペレーターへ引き継ぎ。', glyph: 'sparkles' as const, tone: 'purple' as const },
        { title: '6言語双方向翻訳', desc: '母語のまま返信でき、顧客側には選択言語で自動表示。', glyph: 'globe' as const, tone: 'blue' as const },
        { title: '決済確認後3秒で開通', desc: 'マルチチェーン USDT/USDC および Apple Pay / Google Pay に対応。', glyph: 'wallet' as const, tone: 'emerald' as const }
      ],
      showTitle: '実運用コンソールと開発者エコシステム',
      show1Title: '多言語 AI オペレーターコンソール',
      show1Desc: 'リアルタイム入力プレビュー、AI 応答候補、6言語翻訳、チケット管理を統合。',
      show2Title: '1行埋め込み & 完全 REST API',
      show2Desc: 'REST API、Webhook リアルタイム通知、WordPress プラグイン、各OSアプリを提供。',
      pricingHeading: '明朗な料金プラン · 決済後すぐ利用可能',
      pricingSub: 'マルチチェーン安定通貨および Apple Pay / Google Pay 決済確認後 3 秒で自動開通',
      plans: [
        { key: 'monthly', name: '月額スターター', desc: '小規模チーム・新規立ち上げ向け', monthlyUsd: 29, yearlyUsd: 299, features: ['7日間フル機能無料トライアル', 'AI ナレッジ検索と多言語翻訳', '訪問者チャット無制限・Web/H5埋め込み', 'Telegram 通知とチケット管理'], ctaText: 'スターターを選択' },
        { key: 'annual', name: 'クラウド年額版', desc: '席数無制限・複数ブランド対応の定番プラン', monthlyUsd: 29, yearlyUsd: 299, popular: true, features: ['オペレーター席数無制限・複数受信箱', '入力プレビューとスラッシュ定型文', '完全公開 API と Webhook 通知', '電子領収書・優先技術サポート'], ctaText: '年額版を選択' },
        { key: 'private', name: 'プライベート構築版', desc: '自社サーバー完結でデータ完全保有', monthlyUsd: 149, yearlyUsd: 1499, features: ['自社サーバー独立デプロイ', 'コンソール・アプリのホワイトラベル対応', '専用 DB と独自ドメイン証明書', '年間アップデートと導入支援'], ctaText: 'プライベート版を選択' }
      ]
    },
    ko: {
      kicker: 'KeenChat Cloud · 6개 언어 AI 고객지원',
      heroPre: '모든 방문객 문의에 ',
      heroHl: '3초 이내 전문 응답',
      heroSub: 'AI 지식베이스 자동 응대, 실시간 다국어 번역, 멀티 플랫폼 상담 콘솔 및 프라이빗 컨테이너 배포를 제공합니다.',
      ctaTrial: '7일 무료 체험 시작',
      ctaDocs: '오픈 API 문서',
      ctaDl: '클라이언트 다운로드',
      caps: [
        { title: '한 줄 코드 즉시 삽입', desc: '경량 비동기 위젯으로 웹사이트, H5, WordPress에 바로 적용.', glyph: 'code' as const, tone: 'indigo' as const },
        { title: 'AI + 상담원 매끄러운 전환', desc: '문서를 자동 학습하고 복잡한 문의는 실시간 상담원에게 즉시 인계.', glyph: 'sparkles' as const, tone: 'purple' as const },
        { title: '실시간 양방향 번역', desc: '모국어로 답장하면 방문객 언어로 자동 번역 표시.', glyph: 'globe' as const, tone: 'blue' as const },
        { title: '결제 후 3초 자동 개통', desc: '멀티체인 USDT/USDC 및 Apple Pay / Google Pay 결제 지원.', glyph: 'wallet' as const, tone: 'emerald' as const }
      ],
      showTitle: '실제 상담 콘솔 및 개발자 생태계',
      show1Title: '다국어 AI 상담원 콘솔',
      show1Desc: '실시간 입력 미리보기, AI 추천 답변, 6개 언어 번역 및 티켓 워크플로우 통합.',
      show2Title: '한 줄 삽입 및 전체 REST API',
      show2Desc: 'REST API, 실시간 Webhook, WordPress 플러그인 및 데스크톱/모바일 앱 지원.',
      pricingHeading: '투명한 구독 요금제 · 즉시 활성화',
      pricingSub: '멀티체인 스테이블코인 및 Apple Pay / Google Pay 지원, 확인 후 3초 내 자동 개통',
      plans: [
        { key: 'monthly', name: '월간 스타터', desc: '스타트업 및 소규모 글로벌 팀에 적합', monthlyUsd: 29, yearlyUsd: 299, features: ['7일 전체 기능 무료 체험', 'AI 지식 검색 및 다국어 자동 번역', '무제한 방문객 채팅 및 Web/H5 위젯', 'Telegram 알림 및 티켓 연동'], ctaText: '스타터 선택' },
        { key: 'annual', name: '클라우드 그로스', desc: '무제한 좌석과 멀티 브랜드 수신함', monthlyUsd: 29, yearlyUsd: 299, popular: true, features: ['무제한 상담원 좌석 및 다중 채널', '실시간 입력 미리보기 및 빠른 답변', '전체 오픈 API 및 Webhook 이벤트', '전자 영수증 및 우선 기술 지원'], ctaText: '그로스 선택' },
        { key: 'private', name: '프라이빗 구축형', desc: '자체 서버 100% 데이터 주권 보장', monthlyUsd: 149, yearlyUsd: 1499, features: ['자체 서버 독립 배포 및 로컬 보관', '상담 콘솔·앱 화이트라벨 커스텀', '독립 DB 및 커스텀 도메인 인증서', '연간 업그레이드 및 아키텍처 지원'], ctaText: '프라이빗 선택' }
      ]
    },
    pt: {
      kicker: 'KeenChat Cloud · Suporte IA em 6 Idiomas',
      heroPre: 'Responda cada visitante em ',
      heroHl: 'menos de 3 segundos com IA',
      heroSub: 'Combine base de conhecimento IA, tradução em tempo real, console multicanal e entrega em contêiner privado.',
      ctaTrial: 'Testar Grátis por 7 Dias',
      ctaDocs: 'Ver Docs API',
      ctaDl: 'Baixar Aplicativos',
      caps: [
        { title: 'Instalação em 1 Linha', desc: 'Widget assíncrono leve para sites, H5 e WordPress.', glyph: 'code' as const, tone: 'indigo' as const },
        { title: 'IA + Atendimento Humano', desc: 'Indexa documentação e transfere dúvidas complexas para agentes ao vivo.', glyph: 'sparkles' as const, tone: 'purple' as const },
        { title: 'Tradução em Tempo Real', desc: 'Agentes respondem no próprio idioma e clientes leem em 6 idiomas.', glyph: 'globe' as const, tone: 'blue' as const },
        { title: 'Ativação em 3 Segundos', desc: 'Pagamento com USDT/USDC ou Apple Pay / Google Pay com liberação automática.', glyph: 'wallet' as const, tone: 'emerald' as const }
      ],
      showTitle: 'Console de Agentes e Ecossistema API',
      show1Title: 'Console Multilíngue com IA',
      show1Desc: 'Prévia de digitação, sugestões IA, tradução em 6 idiomas e fluxo de tickets.',
      show2Title: 'Embed em 1 Linha e API REST',
      show2Desc: 'API REST completa, Webhooks em tempo real, plugin WordPress e apps cliente.',
      pricingHeading: 'Planos Transparentes · Ativação Imediata',
      pricingSub: 'Aceita stablecoins multicadeia e Apple Pay / Google Pay com ativação automática em 3 segundos',
      plans: [
        { key: 'monthly', name: 'Mensal Starter', desc: 'Ideal para startups e pequenas equipes', monthlyUsd: 29, yearlyUsd: 299, features: ['Teste grátis completo de 7 dias', 'Base de conhecimento IA e tradução', 'Chats ilimitados e widget Web/H5', 'Alertas no Telegram e tickets'], ctaText: 'Escolher Starter' },
        { key: 'annual', name: 'Cloud Growth', desc: 'Assentos ilimitados e múltiplas marcas', monthlyUsd: 29, yearlyUsd: 299, popular: true, features: ['Assentos ilimitados e caixas multimarca', 'Prévia ao vivo e respostas rápidas', 'API aberta completa e Webhooks', 'Recibo eletrônico e suporte prioritário'], ctaText: 'Escolher Growth' },
        { key: 'private', name: 'Privado Auto-hospedado', desc: '100% controle de dados no seu servidor', monthlyUsd: 149, yearlyUsd: 1499, features: ['Implantação dedicada no seu servidor', 'Marca branca no console e clientes', 'Banco dedicado e domínio próprio', 'Atualizações anuais e suporte técnico'], ctaText: 'Escolher Privado' }
      ]
    }
  }
  return dict[lang.value] || dict.zh
})

const plans = computed(() => homeCopy.value.plans)
const capabilities = computed(() => homeCopy.value.caps)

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
        <span class="kc-kicker">{{ homeCopy.kicker }}</span>
      </div>
      <h1 class="kc-hero-title">
        {{ homeCopy.heroPre }}<span class="kc-gradient-text">{{ homeCopy.heroHl }}</span>
      </h1>
      <p class="kc-hero-sub">
        {{ homeCopy.heroSub }}
      </p>
      <div class="kc-hero-actions">
        <KsButton variant="primary" size="lg" @click="goToRegister">
          {{ homeCopy.ctaTrial }}
        </KsButton>
        <KsButton variant="secondary" size="lg" @click="emit('navigate', 'docs')">
          {{ homeCopy.ctaDocs }}
        </KsButton>
        <KsButton variant="ghost" size="lg" @click="emit('navigate', 'downloads')">
          {{ homeCopy.ctaDl }}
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
        <h2>{{ homeCopy.showTitle }}</h2>
      </div>
      <div class="kc-showcase-grid">
        <article class="kc-showcase-card">
          <div class="kc-showcase-media">
            <img
              :src="'/website/showcase/agent-console.jpg'"
              :alt="homeCopy.show1Title"
              loading="lazy"
            />
          </div>
          <div class="kc-showcase-body">
            <h3>{{ homeCopy.show1Title }}</h3>
            <p>{{ homeCopy.show1Desc }}</p>
          </div>
        </article>
        <article class="kc-showcase-card">
          <div class="kc-showcase-media">
            <img
              :src="'/website/showcase/developer-docs.jpg'"
              :alt="homeCopy.show2Title"
              loading="lazy"
            />
          </div>
          <div class="kc-showcase-body">
            <h3>{{ homeCopy.show2Title }}</h3>
            <p>{{ homeCopy.show2Desc }}</p>
          </div>
        </article>
      </div>
    </section>

    <section id="pricing" class="kc-pricing-section">
      <KsPricingCheckout
        :heading="homeCopy.pricingHeading"
        :subheading="homeCopy.pricingSub"
        :locale="locale"
        :plans="plans"
        :trial-pack="null"
        :addon-pack="null"
        default-plan-key="annual"
        default-cycle="yearly"
        :loading="checkoutSubmitting"
        @pay="handleCheckoutSubmit"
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
