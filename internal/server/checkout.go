package server

import (
	"bytes"
	"context"
	"encoding/json"
	"fmt"
	"html"
	"io"
	"math"
	"net/http"
	"net/url"
	"os"
	"sort"
	"strconv"
	"strings"
	"sync"
	"time"

	"github.com/google/uuid"

	"github.com/tongyu/tongyu/internal/auth"
	"github.com/tongyu/tongyu/internal/checkout"
	"github.com/tongyu/tongyu/internal/realtime"
	"github.com/tongyu/tongyu/internal/telegram"
)

type planCatalogItem struct {
	Plan                string   `json:"plan"`
	TitleZh             string   `json:"titleZh"`
	TitleEn             string   `json:"titleEn"`
	BillingCycle        string   `json:"billingCycle"`
	PriceUSD            string   `json:"priceUsd"`
	SeatLimit           int      `json:"seatLimit"`
	MonthlyMessageLimit int      `json:"monthlyMessageLimit"`
	MonthlyAILimit      int      `json:"monthlyAiLimit"`
	HighlightsZh        []string `json:"highlightsZh"`
	HighlightsEn        []string `json:"highlightsEn"`
}

// checkoutCatalog returns the self-service plan catalog aligned with KitSpry year-end volume pricing:
// - STARTER: $29/mo monthly team plan
// - GROWTH: $299/yr Managed Cloud annual plan (unlimited seats, equivalent to ~$24.9/mo)
// - ENTERPRISE: $1,499/yr Private VPS annual plan (dedicated server, unlimited seats/domains)
func (a *API) checkoutCatalog() []planCatalogItem {
	cfg := a.cfg.Checkout
	starter := firstNonEmpty(cfg.StarterPriceUSD, "29")
	growth := firstNonEmpty(cfg.GrowthPriceUSD, "299")
	ent := firstNonEmpty(cfg.EntPriceUSD, "1499")
	return []planCatalogItem{
		{
			Plan: "STARTER", TitleZh: "专业月付版 Pro", TitleEn: "Pro Monthly Plan",
			BillingCycle: "monthly",
			PriceUSD: starter, SeatLimit: 10, MonthlyMessageLimit: 100000, MonthlyAILimit: 10000,
			HighlightsZh: []string{"灵活按月订阅 · 不限坐席数量", "网站/H5 实时聊天 + AI 知识库与开放 API", "Telegram 新消息实时推送与双向回复"},
			HighlightsEn: []string{"Flexible monthly billing · unlimited seats", "Web/H5 live chat, AI knowledge base & Open API", "Instant Telegram notifications & 2-way replies"},
		},
		{
			Plan: "GROWTH", TitleZh: "云托管年付版 Cloud", TitleEn: "Managed Cloud (Annual)",
			BillingCycle: "annual",
			PriceUSD: growth, SeatLimit: 9999, MonthlyMessageLimit: 1000000, MonthlyAILimit: 100000,
			HighlightsZh: []string{"不限坐席数量（免按坐席加收费用）· 折合约 $24.9/月", "AI 知识库全天候自动接待 + 坐席助手", "Telegram 双向实时回复、多渠道引导与 3 个域名"},
			HighlightsEn: []string{"Unlimited agent seats · $0 per-agent fee (~$24.9/mo)", "24/7 AI Knowledge Base Auto-Reply & Agent Copilot", "2-Way Telegram live replies & up to 3 domains"},
		},
		{
			Plan: "ENTERPRISE", TitleZh: "私有化部署版 Private", TitleEn: "Private VPS (Annual)",
			BillingCycle: "annual",
			PriceUSD: ent, SeatLimit: 9999, MonthlyMessageLimit: 10000000, MonthlyAILimit: 1000000,
			HighlightsZh: []string{"独立服务器整套部署 · 100% 数据主权", "不限坐席与域名 · 服务端访客 SSO 票据", "全量白标去版权、S3 归档与 1v1 交付运维"},
			HighlightsEn: []string{"Dedicated Private VPS deployment · 100% data ownership", "Unlimited seats & domains · Verified Visitor SSO", "100% White-Label, S3 storage & dedicated onboarding"},
		},
	}
}

// calculateCheckoutAmount computes the effective subscription duration (in months) and USD total.
// Annual plans bill in whole 12-month periods using the flat annual PriceUSD (aligned with KitSpry);
// monthly plans bill per month with a 15% discount when purchasing 12+ months at once.
func calculateCheckoutAmount(item planCatalogItem, requestedMonths int) (int, float64, error) {
	unitPrice, err := strconv.ParseFloat(item.PriceUSD, 64)
	if err != nil || unitPrice <= 0 {
		return 0, 0, fmt.Errorf("invalid plan unit price")
	}
	months := requestedMonths
	if months <= 0 {
		months = 1
	}
	if strings.EqualFold(item.BillingCycle, "annual") {
		years := (months + 11) / 12
		if years < 1 {
			years = 1
		}
		return years * 12, unitPrice * float64(years), nil
	}
	total := unitPrice * float64(months)
	if months >= 12 {
		total = total * 0.85
	}
	return months, total, nil
}

// unifiedPayChains returns the unified 7-chain order shared across all KitSpry self-operated checkouts.
func unifiedPayChains() []map[string]string {
	return []map[string]string{
		{"key": "tron", "label": "TRON (TRC-20)", "badgeZh": "最常用", "badgeEn": "Most Popular"},
		{"key": "arb", "label": "Arbitrum One", "badgeZh": "最省手续费 <$0.05", "badgeEn": "Lowest Fee"},
		{"key": "bsc", "label": "BSC (BEP-20)", "badgeZh": "低费", "badgeEn": "Low Fee"},
		{"key": "base", "label": "Base", "badgeZh": "极速", "badgeEn": "Fast"},
		{"key": "polygon", "label": "Polygon", "badgeZh": "低费", "badgeEn": "Low Fee"},
		{"key": "solana", "label": "Solana (SPL)", "badgeZh": "快速确认", "badgeEn": "<1s"},
		{"key": "eth", "label": "Ethereum (ERC-20)", "badgeZh": "主网", "badgeEn": "Mainnet"},
	}
}

// publicCheckoutPlans exposes self-service plan metadata and unified 7-chain config to the website and console.
func (a *API) publicCheckoutPlans(w http.ResponseWriter, r *http.Request) {
	respond(w, 200, map[string]any{
		"enabled":      a.checkout != nil && a.checkout.Enabled(),
		"checkoutBase": a.cfg.Checkout.BaseURL,
		"proSourceUrl": a.cfg.Checkout.ProSourceURL,
		"edition":      a.cfg.Edition,
		"defaultChain": "tron",
		"defaultCoin":  "USDT",
		"coins":        []string{"USDT", "USDC"},
		"chains":       unifiedPayChains(),
		"plans":        a.checkoutCatalog(),
	})
}

// adminCreateCheckout creates a multi-chain USDT/USDC checkout session on NexaVault or an official Telegram Stars (Apple Pay / Google Pay) checkout deep link.
func (a *API) adminCreateCheckout(w http.ResponseWriter, r *http.Request, p auth.Principal) {
	var in struct {
		Plan          string `json:"plan"`
		Months        int    `json:"months"`
		ChainKey      string `json:"chainKey"`
		Coin          string `json:"coin"`
		PaymentMethod string `json:"paymentMethod"`
		Lang          string `json:"lang"`
		ReturnURL     string `json:"returnUrl"`
	}
	if !decode(w, r, &in) {
		return
	}
	methodUpper := strings.ToUpper(strings.TrimSpace(in.PaymentMethod))
	isStarsCard := methodUpper == "CARD" || methodUpper == "STARS" || strings.EqualFold(strings.TrimSpace(in.Coin), "XTR")
	if !isStarsCard && (a.checkout == nil || !a.checkout.Enabled()) {
		failCode(w, 503, "CHECKOUT_NOT_CONFIGURED", "在线收银服务暂未启用，请联系客服协助开通")
		return
	}
	planKey := strings.ToUpper(strings.TrimSpace(in.Plan))
	months := in.Months
	if months <= 0 {
		months = 1
	}
	if months > 36 {
		fail(w, 400, "单次购买月数不能超过 36 个月")
		return
	}

	var matched *planCatalogItem
	for _, item := range a.checkoutCatalog() {
		if item.Plan == planKey {
			cp := item
			matched = &cp
			break
		}
	}
	if matched == nil {
		fail(w, 400, "无效的套餐类型")
		return
	}

	effectiveMonths, total, err := calculateCheckoutAmount(*matched, months)
	if err != nil {
		fail(w, 500, "套餐价格配置不合法")
		return
	}
	months = effectiveMonths
	amountStr := strconv.FormatFloat(total, 'f', 2, 64)
	amountStr = strings.TrimRight(strings.TrimRight(amountStr, "0"), ".")

	lang := normalizeCheckoutLang(in.Lang)
	title := fmt.Sprintf("%s (%d mo)", matched.TitleEn, months)
	if lang == "zh" {
		title = fmt.Sprintf("%s（%d 个月）", matched.TitleZh, months)
	}

	nowUnix := time.Now().Unix()
	hexTenant := strings.ReplaceAll(p.TenantID.String(), "-", "")
	mchOrderNo := fmt.Sprintf("TY_%s_%dM_%s_%d", matched.Plan, months, hexTenant, nowUnix)
	if isStarsCard {
		shortPlan := "S"
		if matched.Plan == "GROWTH" {
			shortPlan = "G"
		} else if matched.Plan == "ENTERPRISE" {
			shortPlan = "E"
		}
		tgStartParam := fmt.Sprintf("kc_%s%d_%s_%d", shortPlan, months, hexTenant, nowUnix)
		tgCheckoutURL := "https://t.me/KitSpryAIBot?start=" + tgStartParam
		orderNo := fmt.Sprintf("KCS_%d", nowUnix)
		a.recordAudit(r.Context(), p.TenantID, "AGENT", p.AgentID, "checkout.created", "subscription", p.TenantID, map[string]any{
			"orderNo": orderNo, "mchOrderNo": mchOrderNo, "plan": matched.Plan, "months": months, "amountUsd": amountStr, "chainKey": "telegram", "coin": "XTR",
		})
		cacheCheckoutPulseAttribution(mchOrderNo, orderNo, extractPulseAttributionFromRequest(r))
		a.notifyCheckoutCreatedOps(p.TenantID, matched.Plan, matched.TitleZh, months, amountStr, orderNo, mchOrderNo)
		respond(w, 200, map[string]any{
			"orderNo":        orderNo,
			"mchOrderNo":     mchOrderNo,
			"checkoutUrl":    tgCheckoutURL,
			"payAddress":     "",
			"deepLink":       tgCheckoutURL,
			"expectedAmount": amountStr,
			"actualAmount":   "0",
			"status":         "PENDING",
			"chainKey":       "telegram",
			"coin":           "XTR",
			"amountUsd":      amountStr,
			"plan":           matched.Plan,
			"months":         months,
		})
		return
	}
	returnURL := strings.TrimSpace(in.ReturnURL)
	if returnURL == "" {
		returnURL = a.cfg.PublicBaseURL + "/console/?surface=agent"
	}
	notifyURL := ""
	if strings.HasPrefix(strings.ToLower(a.cfg.PublicBaseURL), "http") && !strings.Contains(a.cfg.PublicBaseURL, "localhost") && !strings.Contains(a.cfg.PublicBaseURL, "127.0.0.1") {
		notifyURL = a.cfg.PublicBaseURL + "/api/v1/webhooks/checkout"
	}

	chainKey := checkout.NormalizeChainKey(in.ChainKey)
	coin := checkout.NormalizeCoin(in.Coin)
	created, err := a.checkout.CreateDeposit(r.Context(), checkout.CreateOrderInput{
		MchOrderNo: mchOrderNo,
		UserID:     p.TenantID.String(),
		ChainKey:   chainKey,
		Coin:       coin,
		AmountUSD:  amountStr,
		Title:      title,
		NotifyURL:  notifyURL,
		ReturnURL:  returnURL,
		Lang:       lang,
	})
	if err != nil {
		a.logger.Warn("create checkout order failed", "error", err)
		fail(w, 502, "创建收银台订单失败："+err.Error())
		return
	}

	a.recordAudit(r.Context(), p.TenantID, "AGENT", p.AgentID, "checkout.created", "subscription", p.TenantID, map[string]any{
		"orderNo": created.OrderNo, "mchOrderNo": mchOrderNo, "plan": matched.Plan, "months": months, "amountUsd": amountStr, "chainKey": chainKey, "coin": coin,
	})
	cacheCheckoutPulseAttribution(mchOrderNo, created.OrderNo, extractPulseAttributionFromRequest(r))
	a.notifyCheckoutCreatedOps(p.TenantID, matched.Plan, matched.TitleZh, months, amountStr, created.OrderNo, mchOrderNo)
	expectedAmount := firstNonEmpty(created.Amount, amountStr)
	orderStatus := firstNonEmpty(created.Status, "PENDING")
	respond(w, 200, map[string]any{
		"orderNo":        created.OrderNo,
		"mchOrderNo":     mchOrderNo,
		"checkoutUrl":    created.CheckoutURL,
		"payAddress":     created.PayAddress,
		"deepLink":       created.DeepLink,
		"expectedAmount": expectedAmount,
		"actualAmount":   firstNonEmpty(created.ActualAmount, "0"),
		"status":         orderStatus,
		"chainKey":       firstNonEmpty(created.ChainKey, chainKey),
		"coin":           firstNonEmpty(created.Coin, coin),
		"amountUsd":      amountStr,
		"plan":           matched.Plan,
		"months":         months,
	})
}

// checkoutWebhook handles NexaVault DEPOSIT_CONFIRMED callbacks and upgrades tenant_subscription idempotently.
func (a *API) checkoutWebhook(w http.ResponseWriter, r *http.Request) {
	if a.checkout == nil || !a.checkout.Enabled() {
		w.WriteHeader(http.StatusNotFound)
		return
	}
	raw, err := io.ReadAll(io.LimitReader(r.Body, 1<<20))
	if err != nil {
		w.WriteHeader(http.StatusBadRequest)
		return
	}
	dec := json.NewDecoder(strings.NewReader(string(raw)))
	dec.UseNumber()
	var payload map[string]any
	if err := dec.Decode(&payload); err != nil {
		w.WriteHeader(http.StatusBadRequest)
		return
	}
	if !a.checkout.VerifyWebhook(payload) {
		a.logger.Warn("checkout webhook signature mismatch")
		w.WriteHeader(http.StatusUnauthorized)
		return
	}

	event, _ := payload["event"].(string)
	if event != "DEPOSIT_CONFIRMED" {
		w.Header().Set("Content-Type", "text/plain; charset=utf-8")
		_, _ = w.Write([]byte("SUCCESS"))
		return
	}

	mchOrderNo, _ := payload["mchOrderNo"].(string)
	orderNo, _ := payload["orderNo"].(string)
	txHash, _ := payload["txHash"].(string)
	coin := fmt.Sprint(payload["coin"])
	actualStr := fmt.Sprint(payload["actualAmount"])

	statusCode, err := a.fulfillCheckoutOrder(r.Context(), mchOrderNo, orderNo, coin, actualStr, txHash)
	if err != nil {
		w.WriteHeader(statusCode)
		return
	}
	w.Header().Set("Content-Type", "text/plain; charset=utf-8")
	_, _ = w.Write([]byte("SUCCESS"))
}

// starsCheckoutWebhook 接收官方 @KitSpryAIBot 经统一 SSO 签名回调的 Telegram Stars（Apple Pay / Google Pay）已支付事件并幂等开通套餐。
func (a *API) starsCheckoutWebhook(w http.ResponseWriter, r *http.Request) {
	authHeader := strings.TrimSpace(r.Header.Get("Authorization"))
	if !strings.HasPrefix(strings.ToLower(authHeader), "bearer ") {
		fail(w, http.StatusUnauthorized, "unauthorized")
		return
	}
	rawToken := strings.TrimSpace(authHeader[7:])
	claims, ok := verifyKitsprySSOAssertion(rawToken, "https://chat.kitspry.com")
	if !ok || !isClaimAdmin(claims) {
		fail(w, http.StatusForbidden, "forbidden")
		return
	}
	var in struct {
		MchOrderNo string `json:"mchOrderNo"`
		OrderNo    string `json:"orderNo"`
		AmountUSD  string `json:"amountUsd"`
		ChargeID   string `json:"chargeId"`
	}
	if !decode(w, r, &in) {
		return
	}
	code, err := a.fulfillCheckoutOrder(r.Context(), strings.TrimSpace(in.MchOrderNo), strings.TrimSpace(in.OrderNo), "XTR", strings.TrimSpace(in.AmountUSD), strings.TrimSpace(in.ChargeID))
	if err != nil {
		fail(w, code, err.Error())
		return
	}
	respond(w, http.StatusOK, map[string]any{"ok": true, "mchOrderNo": in.MchOrderNo})
}

// fulfillCheckoutOrder idempotently verifies settlement coin/amount, extends subscription validity
// (including proportional extra days for overpaid USDT/USDC), and records the paid audit entry.
func (a *API) fulfillCheckoutOrder(ctx context.Context, mchOrderNo, orderNo, coin, actualStr, txHash string) (int, error) {
	// Expected format: TY_<PLAN>_<N>M_<32HEX>_<TS>
	parts := strings.Split(mchOrderNo, "_")
	if len(parts) < 5 || parts[0] != "TY" {
		return http.StatusOK, nil
	}
	planKey := parts[1]
	monthsStr := strings.TrimSuffix(parts[2], "M")
	months, mErr := strconv.Atoi(monthsStr)
	tenantID, uErr := uuid.Parse(parts[3])
	if mErr != nil || months <= 0 || uErr != nil {
		return http.StatusBadRequest, fmt.Errorf("invalid mchOrderNo format")
	}

	var matched *planCatalogItem
	for _, item := range a.checkoutCatalog() {
		if item.Plan == planKey {
			cp := item
			matched = &cp
			break
		}
	}
	if matched == nil {
		return http.StatusOK, nil
	}

	// Verify settlement coin and paid amount against server-side plan catalog before granting subscription.
	cleanCoin := strings.ToUpper(strings.TrimSpace(coin))
	if cleanCoin != "USDT" && cleanCoin != "USDC" && cleanCoin != "XTR" {
		a.logger.Warn("checkout webhook unsupported coin", "mchOrderNo", mchOrderNo, "coin", cleanCoin)
		return http.StatusBadRequest, fmt.Errorf("unsupported coin")
	}
	_, expectedTotal, pErr := calculateCheckoutAmount(*matched, months)
	if pErr != nil {
		return http.StatusInternalServerError, pErr
	}
	cleanActual := strings.TrimSpace(actualStr)
	actualAmt, aErr := strconv.ParseFloat(cleanActual, 64)
	if aErr != nil || actualAmt+0.0045 < expectedTotal {
		a.logger.Warn("checkout webhook underpaid", "mchOrderNo", mchOrderNo, "expected", expectedTotal, "actual", cleanActual)
		return http.StatusBadRequest, fmt.Errorf("underpaid")
	}

	// Calculate proportional extra validity days when the buyer overpays beyond the invoice total.
	extraDays := 0
	if actualAmt > expectedTotal+0.01 && expectedTotal > 0 {
		dailyRate := expectedTotal / float64(months*30)
		if dailyRate > 0 {
			extraDays = int(math.Floor((actualAmt - expectedTotal) / dailyRate))
		}
	}

	tx, err := a.db.Begin(ctx)
	if err != nil {
		return http.StatusInternalServerError, err
	}
	defer tx.Rollback(ctx) //nolint:errcheck

	// Advisory lock per order guarantees idempotency on concurrent webhook/poll retries.
	if _, err := tx.Exec(ctx, `select pg_advisory_xact_lock(hashtextextended($1, 0))`, mchOrderNo); err != nil {
		return http.StatusInternalServerError, err
	}
	var alreadyProcessed bool
	if err := tx.QueryRow(ctx, `
		select exists(
			select 1 from audit_log
			 where tenant_id = $1 and action = 'checkout.paid' and detail ->> 'mchOrderNo' = $2
		)`, tenantID, mchOrderNo).Scan(&alreadyProcessed); err != nil {
		return http.StatusInternalServerError, err
	}
	if alreadyProcessed {
		_ = tx.Commit(ctx)
		return http.StatusOK, nil
	}

	var tenantExists bool
	if err := tx.QueryRow(ctx, `select exists(select 1 from tenant where id = $1)`, tenantID).Scan(&tenantExists); err != nil {
		return http.StatusInternalServerError, err
	}
	if !tenantExists {
		a.logger.Warn("checkout webhook ignored: tenant not found", "tenantId", tenantID, "mchOrderNo", mchOrderNo)
		_ = tx.Commit(ctx)
		return http.StatusOK, nil
	}

	intervalExpr := fmt.Sprintf("%d months", months)
	if _, err := tx.Exec(ctx, `
		insert into tenant_subscription(tenant_id, plan, status, seat_limit, monthly_message_limit, monthly_ai_limit, service_starts_at, service_ends_at, updated_at)
		values($1, $2, 'ACTIVE', $3, $4, $5, now(), now() + $6::interval + make_interval(days => $7), now())
		on conflict (tenant_id) do update
		   set plan = case
		                when tenant_subscription.status = 'ACTIVE'
		                 and (tenant_subscription.service_ends_at is null or tenant_subscription.service_ends_at > now())
		                 and (case tenant_subscription.plan when 'ENTERPRISE' then 3 when 'GROWTH' then 2 when 'STARTER' then 1 else 0 end)
		                   > (case excluded.plan when 'ENTERPRISE' then 3 when 'GROWTH' then 2 when 'STARTER' then 1 else 0 end)
		                then tenant_subscription.plan
		                else excluded.plan
		              end,
		       status = 'ACTIVE',
		       seat_limit = greatest(tenant_subscription.seat_limit, excluded.seat_limit),
		       monthly_message_limit = greatest(tenant_subscription.monthly_message_limit, excluded.monthly_message_limit),
		       monthly_ai_limit = greatest(tenant_subscription.monthly_ai_limit, excluded.monthly_ai_limit),
		       service_starts_at = coalesce(tenant_subscription.service_starts_at, now()),
		       service_ends_at = greatest(coalesce(tenant_subscription.service_ends_at, now()), now()) + $6::interval + make_interval(days => $7),
		       updated_at = now()`,
		tenantID, matched.Plan, matched.SeatLimit, matched.MonthlyMessageLimit, matched.MonthlyAILimit, intervalExpr, extraDays); err != nil {
		a.logger.Error("upgrade subscription on checkout failed", "error", err)
		return http.StatusInternalServerError, err
	}

	detailBytes, _ := json.Marshal(map[string]any{
		"orderNo": orderNo, "mchOrderNo": mchOrderNo, "plan": matched.Plan, "months": months, "extraDays": extraDays, "txHash": txHash,
		"coin": cleanCoin, "actualAmount": cleanActual,
	})
	if _, err := tx.Exec(ctx, `
		insert into audit_log(id, tenant_id, actor_type, action, target_type, target_id, detail)
		values(gen_random_uuid(), $1, 'SYSTEM', 'checkout.paid', 'subscription', $1, $2::jsonb)`,
		tenantID, detailBytes); err != nil {
		return http.StatusInternalServerError, err
	}

	if err := tx.Commit(ctx); err != nil {
		return http.StatusInternalServerError, err
	}

	a.publish(ctx, []string{realtime.TenantChannel(tenantID.String()), realtime.PlatformChannel}, realtime.Event{
		Type: "subscription.updated", TenantID: tenantID.String(), Data: map[string]any{"plan": matched.Plan, "status": "ACTIVE"},
	})
	a.notifyCheckoutPaidOps(tenantID, matched.Plan, matched.TitleZh, months, extraDays, cleanCoin, cleanActual, orderNo, mchOrderNo, txHash)
	a.reportCheckoutConversionPulse(tenantID, matched.Plan, matched.TitleZh, months, cleanCoin, actualAmt, orderNo, mchOrderNo)
	return http.StatusOK, nil
}

// adminCheckoutStatus polls NexaVault for a pending checkout order owned by the current tenant
// and triggers idempotent subscription fulfillment once on-chain payment is confirmed.
func (a *API) adminCheckoutStatus(w http.ResponseWriter, r *http.Request, p auth.Principal) {
	mchOrderNo := strings.TrimSpace(r.URL.Query().Get("mchOrderNo"))
	if mchOrderNo == "" {
		fail(w, 400, "缺少订单号 mchOrderNo")
		return
	}
	parts := strings.Split(mchOrderNo, "_")
	if len(parts) < 5 || parts[0] != "TY" {
		fail(w, 400, "无效的订单号格式")
		return
	}
	tenantID, err := uuid.Parse(parts[3])
	if err != nil || tenantID != p.TenantID {
		fail(w, 403, "无权查询该订单状态")
		return
	}

	var alreadyPaid bool
	if err := a.db.QueryRow(r.Context(), `
		select exists(
			select 1 from audit_log
			 where tenant_id = $1 and action = 'checkout.paid' and detail ->> 'mchOrderNo' = $2
		)`, p.TenantID, mchOrderNo).Scan(&alreadyPaid); err == nil && alreadyPaid {
		respond(w, 200, map[string]any{"mchOrderNo": mchOrderNo, "status": "PAID"})
		return
	}

	status := "PENDING"
	actualAmount := "0"
	expectedAmount := ""
	chainKey := ""
	coin := ""
	if a.checkout != nil && a.checkout.Enabled() {
		queried, qErr := a.checkout.QueryDeposit(r.Context(), mchOrderNo)
		if qErr == nil {
			expectedAmount = strings.TrimSpace(queried.ExpectedAmount)
			if v := strings.TrimSpace(queried.ActualAmount); v != "" {
				actualAmount = v
			}
			chainKey = strings.TrimSpace(queried.ChainKey)
			coin = strings.TrimSpace(queried.Coin)
			remoteStatus := strings.ToUpper(strings.TrimSpace(queried.Status))
			if remoteStatus == "PAID" {
				actual := strings.TrimSpace(queried.ActualAmount)
				if actual == "" {
					actual = strings.TrimSpace(queried.ExpectedAmount)
				}
				if code, fErr := a.fulfillCheckoutOrder(r.Context(), mchOrderNo, queried.OrderNo, queried.Coin, actual, queried.TxHash); fErr == nil && code == http.StatusOK {
					status = "PAID"
				}
			} else if remoteStatus != "" {
				status = remoteStatus
			}
		}
	}

	respond(w, 200, map[string]any{
		"mchOrderNo":     mchOrderNo,
		"status":         status,
		"actualAmount":   actualAmount,
		"expectedAmount": expectedAmount,
		"chainKey":       chainKey,
		"coin":           coin,
	})
}

// checkoutOrderItem represents a tenant subscription checkout record merged from audit_log events.
type checkoutOrderItem struct {
	OrderNo    string     `json:"orderNo"`
	MchOrderNo string     `json:"mchOrderNo"`
	Plan       string     `json:"plan"`
	Months     int        `json:"months"`
	AmountUSD  string     `json:"amountUsd,omitempty"`
	TxHash     string     `json:"txHash,omitempty"`
	Status     string     `json:"status"`
	CreatedAt  time.Time  `json:"createdAt"`
	PaidAt     *time.Time `json:"paidAt,omitempty"`
}

// checkoutAuditRow holds a raw checkout audit_log entry prior to order merging.
type checkoutAuditRow struct {
	Action    string
	Detail    []byte
	CreatedAt time.Time
}

// recentCheckoutOrders 查询指定租户全量 checkout.created 与 checkout.paid 审计记录并按订单号去重合并，按创建时间倒序返回。
func (a *API) recentCheckoutOrders(ctx context.Context, tenantID uuid.UUID) []checkoutOrderItem {
	if a.db == nil {
		return []checkoutOrderItem{}
	}
	rows, err := a.db.Query(ctx, `
		select action, detail, created_at
		from audit_log
		where tenant_id = $1 and action in ('checkout.created', 'checkout.paid')
		order by created_at desc
		limit 2000`, tenantID)
	if err != nil {
		if a.logger != nil {
			a.logger.Warn("query recent checkout orders failed", "tenantId", tenantID, "error", err)
		}
		return []checkoutOrderItem{}
	}
	defer rows.Close()

	var auditRows []checkoutAuditRow
	for rows.Next() {
		var row checkoutAuditRow
		if scanErr := rows.Scan(&row.Action, &row.Detail, &row.CreatedAt); scanErr != nil {
			continue
		}
		auditRows = append(auditRows, row)
	}
	return mergeCheckoutOrders(auditRows, 0)
}

// mergeCheckoutOrders 按商户订单号（回退网关订单号）合并 checkout.created 与 checkout.paid 记录。
// limit 大于 0 时截断至指定条数，limit 小于等于 0 时返回全部合并结果。
func mergeCheckoutOrders(rows []checkoutAuditRow, limit int) []checkoutOrderItem {
	if len(rows) == 0 {
		return []checkoutOrderItem{}
	}
	byKey := make(map[string]*checkoutOrderItem, len(rows))
	for _, row := range rows {
		var d struct {
			OrderNo    string `json:"orderNo"`
			MchOrderNo string `json:"mchOrderNo"`
			Plan       string `json:"plan"`
			Months     int    `json:"months"`
			AmountUSD  string `json:"amountUsd"`
			TxHash     string `json:"txHash"`
		}
		if len(row.Detail) > 0 {
			_ = json.Unmarshal(row.Detail, &d)
		}
		key := firstNonEmpty(strings.TrimSpace(d.MchOrderNo), strings.TrimSpace(d.OrderNo))
		if key == "" {
			continue
		}
		item, exists := byKey[key]
		if !exists {
			item = &checkoutOrderItem{
				Status:    "PENDING",
				CreatedAt: row.CreatedAt,
			}
			byKey[key] = item
		}
		if d.OrderNo != "" {
			item.OrderNo = d.OrderNo
		}
		if d.MchOrderNo != "" {
			item.MchOrderNo = d.MchOrderNo
		}
		if d.Plan != "" {
			item.Plan = d.Plan
		}
		if d.Months > 0 {
			item.Months = d.Months
		}
		if d.AmountUSD != "" {
			item.AmountUSD = d.AmountUSD
		}
		if d.TxHash != "" {
			item.TxHash = d.TxHash
		}
		if row.Action == "checkout.created" {
			item.CreatedAt = row.CreatedAt
		} else if row.Action == "checkout.paid" {
			item.Status = "PAID"
			paidAt := row.CreatedAt
			item.PaidAt = &paidAt
		}
	}

	out := make([]checkoutOrderItem, 0, len(byKey))
	for _, item := range byKey {
		out = append(out, *item)
	}
	sort.Slice(out, func(i, j int) bool {
		return out[i].CreatedAt.After(out[j].CreatedAt)
	})
	if limit > 0 && len(out) > limit {
		out = out[:limit]
	}
	return out
}

// normalizeCheckoutLang 将结账请求语种归一化为受支持的 6 种语言代码，默认回退至中文。
func normalizeCheckoutLang(raw string) string {
	s := strings.ToLower(strings.TrimSpace(raw))
	switch {
	case strings.HasPrefix(s, "en"):
		return "en"
	case strings.HasPrefix(s, "es"):
		return "es"
	case strings.HasPrefix(s, "ja") || s == "jp":
		return "ja"
	case strings.HasPrefix(s, "ko") || s == "kr":
		return "ko"
	case strings.HasPrefix(s, "pt") || s == "br":
		return "pt"
	default:
		return "zh"
	}
}

// notifyCheckoutCreatedOps 在商户下单后异步推送待支付套餐订单提醒。
func (a *API) notifyCheckoutCreatedOps(tenantID uuid.UUID, plan, titleZh string, months int, amountUSD, orderNo, mchOrderNo string) {
	if a == nil || a.ops == nil || !a.ops.Enabled() {
		return
	}
	go func() {
		ctx, cancel := context.WithTimeout(context.Background(), 8*time.Second)
		defer cancel()
		tenantLabel := tenantID.String()
		if a.db != nil {
			var name, slug string
			if a.db.QueryRow(ctx, `select name, slug from tenant where id = $1`, tenantID).Scan(&name, &slug) == nil {
				tenantLabel = fmt.Sprintf("%s（%s）", name, slug)
			}
		}
		_, _ = a.ops.Notify(ctx, telegram.OpsAlert{
			Title:  "🧾 【KeenChat｜套餐订单已创建】",
			Banner: fmt.Sprintf("待支付 %s USD（%s · %d 个月）", amountUSD, titleZh, months),
			Lines: []string{
				"• <b>所属系统：</b>KeenChat AI 客服（<code>chat.kitspry.com</code>）",
				fmt.Sprintf("• <b>企业租户：</b>%s", html.EscapeString(tenantLabel)),
				"",
				fmt.Sprintf("• <b>订阅套餐：</b>%s（<code>%s</code> · %d 个月）", html.EscapeString(titleZh), html.EscapeString(plan), months),
				fmt.Sprintf("• <b>应付金额：</b><code>%s USD</code>", html.EscapeString(amountUSD)),
				fmt.Sprintf("• <b>订单编号：</b><code>%s</code>", html.EscapeString(mchOrderNo)),
				fmt.Sprintf("• <b>网关单号：</b><code>%s</code>", html.EscapeString(firstNonEmpty(orderNo, "-"))),
				fmt.Sprintf("• <b>下单时间：</b><code>%s</code>（北京时间）", telegram.BeijingTimeNow()),
			},
			ButtonText:      "🔎 打开平台台查看",
			ButtonURL:       a.cfg.PublicBaseURL + "/console/?surface=platform",
			AlertKey:        "keenchat:checkout:created:" + mchOrderNo,
			CooldownSeconds: 3600,
		})
	}()
}

// notifyCheckoutPaidOps 在链上确认并提交订阅升级事务后异步推送到账开通通知。
func (a *API) notifyCheckoutPaidOps(tenantID uuid.UUID, plan, titleZh string, months, extraDays int, coin, actualAmount, orderNo, mchOrderNo, txHash string) {
	if a == nil || a.ops == nil || !a.ops.Enabled() {
		return
	}
	go func() {
		ctx, cancel := context.WithTimeout(context.Background(), 8*time.Second)
		defer cancel()
		tenantLabel := tenantID.String()
		if a.db != nil {
			var name, slug string
			if a.db.QueryRow(ctx, `select name, slug from tenant where id = $1`, tenantID).Scan(&name, &slug) == nil {
				tenantLabel = fmt.Sprintf("%s（%s）", name, slug)
			}
		}
		durationDesc := fmt.Sprintf("%d 个月", months)
		if extraDays > 0 {
			durationDesc += fmt.Sprintf(" + 多付顺延 %d 天", extraDays)
		}
		lines := []string{
			"• <b>所属系统：</b>KeenChat AI 客服（<code>chat.kitspry.com</code>）",
			fmt.Sprintf("• <b>企业租户：</b>%s", html.EscapeString(tenantLabel)),
			"",
			fmt.Sprintf("• <b>升级套餐：</b>%s（<code>%s</code> · %s）", html.EscapeString(titleZh), html.EscapeString(plan), html.EscapeString(durationDesc)),
			fmt.Sprintf("• <b>实付金额：</b><code>%s %s</code>", html.EscapeString(actualAmount), html.EscapeString(coin)),
			fmt.Sprintf("• <b>订单编号：</b><code>%s</code>", html.EscapeString(mchOrderNo)),
		}
		if strings.TrimSpace(orderNo) != "" {
			lines = append(lines, fmt.Sprintf("• <b>网关单号：</b><code>%s</code>", html.EscapeString(orderNo)))
		}
		if strings.TrimSpace(txHash) != "" {
			lines = append(lines, fmt.Sprintf("• <b>链上哈希：</b><code>%s</code>", html.EscapeString(telegram.MaskHash(txHash))))
		}
		lines = append(lines, fmt.Sprintf("• <b>到账时间：</b><code>%s</code>（北京时间）", telegram.BeijingTimeNow()))

		_, _ = a.ops.Notify(ctx, telegram.OpsAlert{
			Title:           "💰 【KeenChat｜套餐升级支付到账】",
			Banner:          fmt.Sprintf("实收 %s %s（%s）", actualAmount, coin, titleZh),
			Lines:           lines,
			ButtonText:      "🔎 打开平台台查看",
			ButtonURL:       a.cfg.PublicBaseURL + "/console/?surface=platform",
			AlertKey:        "keenchat:checkout:paid:" + mchOrderNo,
			CooldownSeconds: 86400,
		})
	}()
}

const defaultPulseConversionURL = "https://kitspry.com/api/pulse/conversion"

type pulseAttribution struct {
	SID         string
	UTMSource   string
	UTMMedium   string
	UTMCampaign string
	Referer     string
	From        string
}

var (
	checkoutAttrMu    sync.RWMutex
	checkoutAttrCache = map[string]pulseAttribution{}
)

// extractPulseAttributionFromRequest 从下单请求的 Cookie 中提取 ks_pulse_sid 与 ks_ft/nv_ft 归因信息。
func extractPulseAttributionFromRequest(r *http.Request) pulseAttribution {
	var attr pulseAttribution
	if r == nil {
		return attr
	}
	if ck, err := r.Cookie("ks_pulse_sid"); err == nil {
		if v, err2 := url.QueryUnescape(strings.TrimSpace(ck.Value)); err2 == nil {
			attr.SID = strings.TrimSpace(v)
		} else {
			attr.SID = strings.TrimSpace(ck.Value)
		}
	}
	ftRaw := ""
	if ck, err := r.Cookie("ks_ft"); err == nil && strings.TrimSpace(ck.Value) != "" {
		ftRaw = ck.Value
	} else if ck, err := r.Cookie("nv_ft"); err == nil && strings.TrimSpace(ck.Value) != "" {
		ftRaw = ck.Value
	}
	if ftRaw != "" {
		if decoded, err := url.QueryUnescape(ftRaw); err == nil {
			ftRaw = decoded
		}
		var m map[string]any
		if json.Unmarshal([]byte(ftRaw), &m) == nil && m != nil {
			str := func(keys ...string) string {
				for _, k := range keys {
					if v, ok := m[k]; ok {
						if s, ok2 := v.(string); ok2 && strings.TrimSpace(s) != "" {
							return strings.TrimSpace(s)
						}
					}
				}
				return ""
			}
			attr.UTMSource = str("utmSource", "utm_source")
			attr.UTMMedium = str("utmMedium", "utm_medium")
			attr.UTMCampaign = str("utmCampaign", "utm_campaign")
			attr.Referer = str("referer", "refHost")
			attr.From = str("from")
		}
	}
	return attr
}

func cacheCheckoutPulseAttribution(mchOrderNo, orderNo string, attr pulseAttribution) {
	if attr.SID == "" && attr.UTMSource == "" && attr.From == "" && attr.Referer == "" {
		return
	}
	checkoutAttrMu.Lock()
	defer checkoutAttrMu.Unlock()
	if len(checkoutAttrCache) >= 2000 {
		checkoutAttrCache = map[string]pulseAttribution{}
	}
	if s := strings.TrimSpace(mchOrderNo); s != "" {
		checkoutAttrCache[s] = attr
	}
	if s := strings.TrimSpace(orderNo); s != "" {
		checkoutAttrCache[s] = attr
	}
}

func lookupCheckoutPulseAttribution(mchOrderNo, orderNo string) pulseAttribution {
	checkoutAttrMu.RLock()
	defer checkoutAttrMu.RUnlock()
	if s := strings.TrimSpace(mchOrderNo); s != "" {
		if v, ok := checkoutAttrCache[s]; ok {
			return v
		}
	}
	if s := strings.TrimSpace(orderNo); s != "" {
		if v, ok := checkoutAttrCache[s]; ok {
			return v
		}
	}
	return pulseAttribution{}
}

// reportCheckoutConversionPulse 在订单事务提交后启动后台异步协程（HTTP 超时不超过 3 秒），
// 向 kitspry-pulse 服务端转化接口回传已确认到账的真实订阅成单数据；任何网络或配置异常均仅记日志而不阻塞履约。
func (a *API) reportCheckoutConversionPulse(tenantID uuid.UUID, plan, titleZh string, months int, coin string, actualAmount float64, orderNo, mchOrderNo string) {
	if a == nil {
		return
	}
	pulseKey := strings.TrimSpace(os.Getenv("PULSE_API_KEY"))
	bridgeSecret := firstNonEmpty(strings.TrimSpace(a.cfg.Telegram.OpsBridgeSecret), strings.TrimSpace(os.Getenv("OPS_BRIDGE_SECRET")))
	if pulseKey == "" && bridgeSecret == "" {
		return
	}
	endpoint := firstNonEmpty(strings.TrimSpace(os.Getenv("PULSE_CONVERSION_URL")), defaultPulseConversionURL)

	site := "chat.kitspry.com"
	if parsed, err := url.Parse(strings.TrimSpace(a.cfg.PublicBaseURL)); err == nil {
		host := strings.ToLower(parsed.Hostname())
		if host != "" && host != "localhost" && host != "127.0.0.1" {
			site = host
		}
	}
	canonicalOrderNo := firstNonEmpty(strings.TrimSpace(mchOrderNo), strings.TrimSpace(orderNo))
	title := fmt.Sprintf("%s（%d 个月）", strings.TrimSpace(titleZh), months)
	if strings.TrimSpace(titleZh) == "" {
		title = fmt.Sprintf("%s (%d mo)", plan, months)
	}
	currency := strings.ToUpper(strings.TrimSpace(coin))
	if currency == "" {
		currency = "USDT"
	}

	go func() {
		ctx, cancel := context.WithTimeout(context.Background(), 3*time.Second)
		defer cancel()

		account := ""
		if a.db != nil {
			var ownerEmail string
			if a.db.QueryRow(ctx, `select email from agent where tenant_id = $1 and role = 'SUPERVISOR' and email <> 'bot@tongyu.local' order by created_at asc limit 1`, tenantID).Scan(&ownerEmail) == nil {
				account = strings.TrimSpace(ownerEmail)
			}
			if account == "" {
				var slug string
				if a.db.QueryRow(ctx, `select slug from tenant where id = $1`, tenantID).Scan(&slug) == nil {
					account = strings.TrimSpace(slug)
				}
			}
		}

		attr := lookupCheckoutPulseAttribution(mchOrderNo, orderNo)
		payload := map[string]any{
			"site":        site,
			"orderNo":     canonicalOrderNo,
			"plan":        plan,
			"title":       title,
			"amount":      actualAmount,
			"amountUsd":   actualAmount,
			"amountCny":   0,
			"currency":    currency,
			"uid":         tenantID.String(),
			"account":     account,
			"sid":         attr.SID,
			"utmSource":   attr.UTMSource,
			"utmMedium":   attr.UTMMedium,
			"utmCampaign": attr.UTMCampaign,
			"referer":     attr.Referer,
			"from":        attr.From,
			"lang":        "zh",
			"isSandbox":   false,
		}
		raw, err := json.Marshal(payload)
		if err != nil {
			return
		}

		req, err := http.NewRequestWithContext(ctx, http.MethodPost, endpoint, bytes.NewReader(raw))
		if err != nil {
			return
		}
		req.Header.Set("Content-Type", "application/json")
		if pulseKey != "" {
			req.Header.Set("x-pulse-key", pulseKey)
		}
		if bridgeSecret != "" {
			req.Header.Set("x-ops-bridge-key", bridgeSecret)
		}

		client := &http.Client{Timeout: 3 * time.Second}
		resp, err := client.Do(req)
		if err != nil {
			if a.logger != nil {
				a.logger.Warn("pulse conversion report failed", "orderNo", canonicalOrderNo, "error", err)
			}
			return
		}
		defer resp.Body.Close()
		_, _ = io.Copy(io.Discard, io.LimitReader(resp.Body, 4096))
		if resp.StatusCode >= 300 && a.logger != nil {
			a.logger.Warn("pulse conversion report rejected", "orderNo", canonicalOrderNo, "status", resp.StatusCode)
		}
	}()
}
