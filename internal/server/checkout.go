package server

import (
	"context"
	"encoding/json"
	"fmt"
	"io"
	"net/http"
	"sort"
	"strconv"
	"strings"
	"time"

	"github.com/google/uuid"

	"github.com/tongyu/tongyu/internal/auth"
	"github.com/tongyu/tongyu/internal/checkout"
	"github.com/tongyu/tongyu/internal/realtime"
)

type planCatalogItem struct {
	Plan                string   `json:"plan"`
	TitleZh             string   `json:"titleZh"`
	TitleEn             string   `json:"titleEn"`
	PriceUSD            string   `json:"priceUsd"`
	SeatLimit           int      `json:"seatLimit"`
	MonthlyMessageLimit int      `json:"monthlyMessageLimit"`
	MonthlyAILimit      int      `json:"monthlyAiLimit"`
	HighlightsZh        []string `json:"highlightsZh"`
	HighlightsEn        []string `json:"highlightsEn"`
}

func (a *API) checkoutCatalog() []planCatalogItem {
	cfg := a.cfg.Checkout
	starter := firstNonEmpty(cfg.StarterPriceUSD, "19")
	growth := firstNonEmpty(cfg.GrowthPriceUSD, "49")
	ent := firstNonEmpty(cfg.EntPriceUSD, "129")
	return []planCatalogItem{
		{
			Plan: "STARTER", TitleZh: "专业版 Starter", TitleEn: "Starter Plan",
			PriceUSD: starter, SeatLimit: 3, MonthlyMessageLimit: 15000, MonthlyAILimit: 1000,
			HighlightsZh: []string{"3 个客服坐席 · 每月 15,000 条消息", "网站/H5 实时聊天 + 群聊与开放 API", "Telegram 新消息实时推送"},
			HighlightsEn: []string{"3 agent seats · 15,000 msgs/mo", "Web/H5 live chat, groups & Open API", "Instant Telegram notifications"},
		},
		{
			Plan: "GROWTH", TitleZh: "旗舰版 Growth", TitleEn: "Growth AI Plan",
			PriceUSD: growth, SeatLimit: 10, MonthlyMessageLimit: 100000, MonthlyAILimit: 10000,
			HighlightsZh: []string{"10 个客服坐席 · 每月 100,000 条消息", "AI 知识库全天候自动接待 + 坐席助手", "Telegram 双向秒回与多渠道自动引导"},
			HighlightsEn: []string{"10 agent seats · 100,000 msgs/mo", "24/7 pgvector AI Auto-Reply & Agent Copilot", "2-Way Telegram live replies & automation"},
		},
		{
			Plan: "ENTERPRISE", TitleZh: "企业版 Enterprise", TitleEn: "Enterprise Plan",
			PriceUSD: ent, SeatLimit: 50, MonthlyMessageLimit: 1000000, MonthlyAILimit: 100000,
			HighlightsZh: []string{"50 个客服坐席 · 每月 1,000,000 条消息", "服务端访客身份票据（SSO 跨端同步）", "全量白标去版权、S3 归档与 Webhook"},
			HighlightsEn: []string{"50 agent seats · 1,000,000 msgs/mo", "Verified Visitor Identity SSO Tokens", "100% White-Label, S3 storage & Webhooks"},
		},
	}
}

// publicCheckoutPlans exposes self-service plan metadata to the website and console.
func (a *API) publicCheckoutPlans(w http.ResponseWriter, r *http.Request) {
	respond(w, 200, map[string]any{
		"enabled":      a.checkout != nil && a.checkout.Enabled(),
		"checkoutBase": a.cfg.Checkout.BaseURL,
		"proSourceUrl": a.cfg.Checkout.ProSourceURL,
		"edition":      a.cfg.Edition,
		"plans":        a.checkoutCatalog(),
	})
}

// adminCreateCheckout creates a multi-chain USDC/USDT checkout session on your own NexaVault gateway.
func (a *API) adminCreateCheckout(w http.ResponseWriter, r *http.Request, p auth.Principal) {
	if a.checkout == nil || !a.checkout.Enabled() {
		failCode(w, 503, "CHECKOUT_NOT_CONFIGURED", "尚未配置自有收银台参数（CHECKOUT_BASE_URL / CHECKOUT_MERCHANT_KEY）")
		return
	}
	var in struct {
		Plan      string `json:"plan"`
		Months    int    `json:"months"`
		Lang      string `json:"lang"`
		ReturnURL string `json:"returnUrl"`
	}
	if !decode(w, r, &in) {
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

	unitPrice, err := strconv.ParseFloat(matched.PriceUSD, 64)
	if err != nil || unitPrice <= 0 {
		fail(w, 500, "套餐价格配置不合法")
		return
	}
	total := unitPrice * float64(months)
	if months >= 12 {
		// 15% annual discount
		total = total * 0.85
	}
	amountStr := strconv.FormatFloat(total, 'f', 2, 64)
	amountStr = strings.TrimRight(strings.TrimRight(amountStr, "0"), ".")

	lang := strings.ToLower(strings.TrimSpace(in.Lang))
	if lang != "en" {
		lang = "zh"
	}
	title := fmt.Sprintf("%s (%d mo)", matched.TitleEn, months)
	if lang == "zh" {
		title = fmt.Sprintf("%s（%d 个月）", matched.TitleZh, months)
	}

	hexTenant := strings.ReplaceAll(p.TenantID.String(), "-", "")
	mchOrderNo := fmt.Sprintf("TY_%s_%dM_%s_%d", matched.Plan, months, hexTenant, time.Now().Unix())
	returnURL := strings.TrimSpace(in.ReturnURL)
	if returnURL == "" {
		returnURL = a.cfg.PublicBaseURL + "/console/?surface=agent"
	}
	notifyURL := ""
	if strings.HasPrefix(strings.ToLower(a.cfg.PublicBaseURL), "http") && !strings.Contains(a.cfg.PublicBaseURL, "localhost") && !strings.Contains(a.cfg.PublicBaseURL, "127.0.0.1") {
		notifyURL = a.cfg.PublicBaseURL + "/api/v1/webhooks/checkout"
	}

	created, err := a.checkout.CreateDeposit(r.Context(), checkout.CreateOrderInput{
		MchOrderNo: mchOrderNo,
		UserID:     p.TenantID.String(),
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
		"orderNo": created.OrderNo, "mchOrderNo": mchOrderNo, "plan": matched.Plan, "months": months, "amountUsd": amountStr,
	})
	respond(w, 200, map[string]any{
		"orderNo":     created.OrderNo,
		"mchOrderNo":  mchOrderNo,
		"checkoutUrl": created.CheckoutURL,
		"amountUsd":   amountStr,
		"plan":        matched.Plan,
		"months":      months,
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

	// Expected format: TY_<PLAN>_<N>M_<32HEX>_<TS>
	parts := strings.Split(mchOrderNo, "_")
	if len(parts) < 5 || parts[0] != "TY" {
		w.Header().Set("Content-Type", "text/plain; charset=utf-8")
		_, _ = w.Write([]byte("SUCCESS"))
		return
	}
	planKey := parts[1]
	monthsStr := strings.TrimSuffix(parts[2], "M")
	months, mErr := strconv.Atoi(monthsStr)
	tenantID, uErr := uuid.Parse(parts[3])
	if mErr != nil || months <= 0 || uErr != nil {
		w.WriteHeader(http.StatusBadRequest)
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
		w.Header().Set("Content-Type", "text/plain; charset=utf-8")
		_, _ = w.Write([]byte("SUCCESS"))
		return
	}

	// Verify settlement coin and paid amount against server-side plan catalog before granting subscription.
	coin := strings.ToUpper(strings.TrimSpace(fmt.Sprint(payload["coin"])))
	if coin != "USDT" && coin != "USDC" {
		a.logger.Warn("checkout webhook unsupported coin", "mchOrderNo", mchOrderNo, "coin", coin)
		w.WriteHeader(http.StatusBadRequest)
		return
	}
	unitPrice, pErr := strconv.ParseFloat(matched.PriceUSD, 64)
	if pErr != nil || unitPrice <= 0 {
		w.WriteHeader(http.StatusInternalServerError)
		return
	}
	expectedTotal := unitPrice * float64(months)
	if months >= 12 {
		expectedTotal = expectedTotal * 0.85
	}
	actualStr := strings.TrimSpace(fmt.Sprint(payload["actualAmount"]))
	actualAmt, aErr := strconv.ParseFloat(actualStr, 64)
	if aErr != nil || actualAmt+0.0045 < expectedTotal {
		a.logger.Warn("checkout webhook underpaid", "mchOrderNo", mchOrderNo, "expected", expectedTotal, "actual", actualStr)
		w.WriteHeader(http.StatusBadRequest)
		return
	}

	tx, err := a.db.Begin(r.Context())
	if err != nil {
		w.WriteHeader(http.StatusInternalServerError)
		return
	}
	defer tx.Rollback(r.Context()) //nolint:errcheck

	// Advisory lock per order guarantees idempotency on concurrent webhook retries.
	if _, err := tx.Exec(r.Context(), `select pg_advisory_xact_lock(hashtextextended($1, 0))`, mchOrderNo); err != nil {
		w.WriteHeader(http.StatusInternalServerError)
		return
	}
	var alreadyProcessed bool
	if err := tx.QueryRow(r.Context(), `
		select exists(
			select 1 from audit_log
			 where tenant_id = $1 and action = 'checkout.paid' and detail ->> 'mchOrderNo' = $2
		)`, tenantID, mchOrderNo).Scan(&alreadyProcessed); err != nil {
		w.WriteHeader(http.StatusInternalServerError)
		return
	}
	if alreadyProcessed {
		_ = tx.Commit(r.Context())
		w.Header().Set("Content-Type", "text/plain; charset=utf-8")
		_, _ = w.Write([]byte("SUCCESS"))
		return
	}

	intervalExpr := fmt.Sprintf("%d months", months)
	if _, err := tx.Exec(r.Context(), `
		insert into tenant_subscription(tenant_id, plan, status, seat_limit, monthly_message_limit, monthly_ai_limit, service_starts_at, service_ends_at, updated_at)
		values($1, $2, 'ACTIVE', $3, $4, $5, now(), now() + $6::interval, now())
		on conflict (tenant_id) do update
		   set plan = excluded.plan,
		       status = 'ACTIVE',
		       seat_limit = greatest(tenant_subscription.seat_limit, excluded.seat_limit),
		       monthly_message_limit = greatest(tenant_subscription.monthly_message_limit, excluded.monthly_message_limit),
		       monthly_ai_limit = greatest(tenant_subscription.monthly_ai_limit, excluded.monthly_ai_limit),
		       service_starts_at = coalesce(tenant_subscription.service_starts_at, now()),
		       service_ends_at = greatest(coalesce(tenant_subscription.service_ends_at, now()), now()) + $6::interval,
		       updated_at = now()`,
		tenantID, matched.Plan, matched.SeatLimit, matched.MonthlyMessageLimit, matched.MonthlyAILimit, intervalExpr); err != nil {
		a.logger.Error("upgrade subscription on checkout failed", "error", err)
		w.WriteHeader(http.StatusInternalServerError)
		return
	}

	detailBytes, _ := json.Marshal(map[string]any{
		"orderNo": orderNo, "mchOrderNo": mchOrderNo, "plan": matched.Plan, "months": months, "txHash": txHash,
	})
	if _, err := tx.Exec(r.Context(), `
		insert into audit_log(id, tenant_id, actor_type, action, target_type, target_id, detail)
		values(gen_random_uuid(), $1, 'SYSTEM', 'checkout.paid', 'subscription', $1, $2::jsonb)`,
		tenantID, detailBytes); err != nil {
		w.WriteHeader(http.StatusInternalServerError)
		return
	}

	if err := tx.Commit(r.Context()); err != nil {
		w.WriteHeader(http.StatusInternalServerError)
		return
	}

	a.publish(r.Context(), []string{realtime.TenantChannel(tenantID.String()), realtime.PlatformChannel}, realtime.Event{
		Type: "subscription.updated", TenantID: tenantID.String(), Data: map[string]any{"plan": matched.Plan, "status": "ACTIVE"},
	})
	w.Header().Set("Content-Type", "text/plain; charset=utf-8")
	_, _ = w.Write([]byte("SUCCESS"))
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

// recentCheckoutOrders queries the tenant's recent checkout.created and checkout.paid audit records
// and returns up to 20 merged order summaries ordered newest first.
func (a *API) recentCheckoutOrders(ctx context.Context, tenantID uuid.UUID) []checkoutOrderItem {
	if a.db == nil {
		return []checkoutOrderItem{}
	}
	rows, err := a.db.Query(ctx, `
		select action, detail, created_at
		from audit_log
		where tenant_id = $1 and action in ('checkout.created', 'checkout.paid')
		order by created_at desc
		limit 60`, tenantID)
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
	return mergeCheckoutOrders(auditRows, 20)
}

// mergeCheckoutOrders combines checkout.created and checkout.paid audit rows by merchant order number
// (falling back to gateway order number) so each order appears once with its latest payment status.
func mergeCheckoutOrders(rows []checkoutAuditRow, limit int) []checkoutOrderItem {
	if len(rows) == 0 || limit <= 0 {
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
	if len(out) > limit {
		out = out[:limit]
	}
	return out
}
