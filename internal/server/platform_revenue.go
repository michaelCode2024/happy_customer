package server

import (
	"encoding/json"
	"math"
	"net/http"
	"sort"
	"strconv"
	"strings"
	"time"

	"github.com/google/uuid"

	"github.com/tongyu/tongyu/internal/auth"
)

// platformRevenueOrderItem 描述平台跨租户订阅订单总表中的单条聚合记录。
type platformRevenueOrderItem struct {
	MchOrderNo   string     `json:"mchOrderNo"`
	OrderNo      string     `json:"orderNo"`
	TenantID     string     `json:"tenantId"`
	TenantName   string     `json:"tenantName"`
	TenantSlug   string     `json:"tenantSlug"`
	Plan         string     `json:"plan"`
	Months       int        `json:"months"`
	AmountUSD    float64    `json:"amountUsd"`
	ActualAmount string     `json:"actualAmount"`
	Coin         string     `json:"coin"`
	Status       string     `json:"status"`
	TxHash       string     `json:"txHash"`
	CreatedAt    time.Time  `json:"createdAt"`
	PaidAt       *time.Time `json:"paidAt,omitempty"`
}

// platformRevenueTrendPoint 描述按日或按月聚合的实收趋势数据点。
type platformRevenueTrendPoint struct {
	Bucket     string  `json:"bucket"`
	RevenueUSD float64 `json:"revenueUsd"`
	Orders     int     `json:"orders"`
}

// platformRevenuePlanStat 描述不同商业套餐（29U/299U/1499U）的成交占比与实收汇总。
type platformRevenuePlanStat struct {
	Plan       string  `json:"plan"`
	Label      string  `json:"label"`
	Orders     int     `json:"orders"`
	RevenueUSD float64 `json:"revenueUsd"`
	SharePct   float64 `json:"sharePct"`
}

// platformSignupChannelStat 描述企业租户注册渠道分布统计项。
type platformSignupChannelStat struct {
	Channel  string  `json:"channel"`
	Label    string  `json:"label"`
	Tenants  int     `json:"tenants"`
	SharePct float64 `json:"sharePct"`
}

// platformRevenueRawAudit 表示从数据库读取的跨租户原始结账审计行。
type platformRevenueRawAudit struct {
	TenantID   uuid.UUID
	TenantName string
	TenantSlug string
	Action     string
	Detail     []byte
	CreatedAt  time.Time
}

// roundUSD 将美元金额保留两位小数，消除浮点尾数误差。
func roundUSD(v float64) float64 {
	return math.Round(v*100) / 100
}

// parseRevenueAmountUSD 从订单实付或标价解析美元实收金额，缺失时回退套餐目录价估算。
func parseRevenueAmountUSD(actualAmount, amountUSD, plan string, months int, catalogPrices map[string]float64) float64 {
	if v, err := strconv.ParseFloat(strings.TrimSpace(actualAmount), 64); err == nil && v > 0 {
		return roundUSD(v)
	}
	if v, err := strconv.ParseFloat(strings.TrimSpace(amountUSD), 64); err == nil && v > 0 {
		return roundUSD(v)
	}
	p := strings.ToUpper(strings.TrimSpace(plan))
	if unit, ok := catalogPrices[p]; ok && unit > 0 {
		m := months
		if m <= 0 {
			m = 1
		}
		if p == "STARTER" {
			return roundUSD(unit * float64(m))
		}
		return roundUSD(unit * float64((m+11)/12))
	}
	return 0
}

// aggregatePlatformRevenueOrders 将跨租户 checkout.created 与 checkout.paid 审计记录按订单号去重合并并按创建时间倒序排列。
func aggregatePlatformRevenueOrders(rows []platformRevenueRawAudit, catalogPrices map[string]float64) []platformRevenueOrderItem {
	byKey := make(map[string]*platformRevenueOrderItem, len(rows))
	for _, row := range rows {
		var d struct {
			OrderNo      string `json:"orderNo"`
			MchOrderNo   string `json:"mchOrderNo"`
			Plan         string `json:"plan"`
			Months       int    `json:"months"`
			AmountUSD    string `json:"amountUsd"`
			ActualAmount string `json:"actualAmount"`
			Coin         string `json:"coin"`
			TxHash       string `json:"txHash"`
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
			item = &platformRevenueOrderItem{
				MchOrderNo: strings.TrimSpace(d.MchOrderNo),
				OrderNo:    strings.TrimSpace(d.OrderNo),
				TenantID:   row.TenantID.String(),
				TenantName: row.TenantName,
				TenantSlug: row.TenantSlug,
				Status:     "PENDING",
				CreatedAt:  row.CreatedAt,
			}
			byKey[key] = item
		}
		if item.TenantName == "" && row.TenantName != "" {
			item.TenantName = row.TenantName
		}
		if item.TenantSlug == "" && row.TenantSlug != "" {
			item.TenantSlug = row.TenantSlug
		}
		if d.OrderNo != "" {
			item.OrderNo = strings.TrimSpace(d.OrderNo)
		}
		if d.MchOrderNo != "" {
			item.MchOrderNo = strings.TrimSpace(d.MchOrderNo)
		}
		if d.Plan != "" {
			item.Plan = strings.ToUpper(strings.TrimSpace(d.Plan))
		}
		if d.Months > 0 {
			item.Months = d.Months
		}
		if d.ActualAmount != "" {
			item.ActualAmount = strings.TrimSpace(d.ActualAmount)
		}
		if d.Coin != "" {
			item.Coin = strings.ToUpper(strings.TrimSpace(d.Coin))
		}
		if d.TxHash != "" {
			item.TxHash = strings.TrimSpace(d.TxHash)
		}
		amt := parseRevenueAmountUSD(d.ActualAmount, d.AmountUSD, item.Plan, item.Months, catalogPrices)
		if amt > 0 && (row.Action == "checkout.paid" || item.AmountUSD <= 0) {
			item.AmountUSD = amt
		}
		if row.Action == "checkout.created" {
			if row.CreatedAt.Before(item.CreatedAt) || item.CreatedAt.IsZero() {
				item.CreatedAt = row.CreatedAt
			}
		} else if row.Action == "checkout.paid" {
			item.Status = "PAID"
			paidAt := row.CreatedAt
			item.PaidAt = &paidAt
		}
	}

	out := make([]platformRevenueOrderItem, 0, len(byKey))
	for _, item := range byKey {
		if item.Coin == "" {
			item.Coin = "USDT"
		}
		out = append(out, *item)
	}
	sort.Slice(out, func(i, j int) bool {
		return out[i].CreatedAt.After(out[j].CreatedAt)
	})
	return out
}

// platformRevenue 返回全平台营收与订阅订单总表及多维分析数据（累计/按日/按月实收趋势、套餐占比、7 天试用转付费率与注册渠道分布）。
func (a *API) platformRevenue(w http.ResponseWriter, r *http.Request, _ auth.Principal) {
	days := queryInt(r, "days", 30)
	if days < 7 {
		days = 7
	}
	if days > 365 {
		days = 365
	}
	statusFilter := strings.ToUpper(strings.TrimSpace(r.URL.Query().Get("status")))
	if statusFilter != "PAID" && statusFilter != "PENDING" {
		statusFilter = "ALL"
	}
	planFilter := strings.ToUpper(strings.TrimSpace(r.URL.Query().Get("plan")))
	if planFilter != "STARTER" && planFilter != "GROWTH" && planFilter != "ENTERPRISE" {
		planFilter = "ALL"
	}
	q := strings.ToLower(strings.TrimSpace(r.URL.Query().Get("q")))
	ordersOnly := strings.TrimSpace(r.URL.Query().Get("orders_only")) == "1"
	limit := queryInt(r, "limit", 10)
	if limit < 1 {
		limit = 10
	}
	if limit > 200 {
		limit = 200
	}
	offset := queryInt(r, "offset", 0)
	if offset < 0 {
		offset = 0
	}

	catalogPrices := make(map[string]float64)
	for _, item := range a.checkoutCatalog() {
		if p, err := strconv.ParseFloat(item.PriceUSD, 64); err == nil {
			catalogPrices[strings.ToUpper(strings.TrimSpace(item.Plan))] = p
		}
	}

	rawAudits := make([]platformRevenueRawAudit, 0, 128)
	if a.db != nil {
		rows, err := a.db.Query(r.Context(), `
			select a.tenant_id, coalesce(t.name, ''), coalesce(t.slug, ''), a.action, a.detail, a.created_at
			  from audit_log a
			  left join tenant t on t.id = a.tenant_id
			 where a.action in ('checkout.created', 'checkout.paid')
			 order by a.created_at desc
			 limit 10000`)
		if err == nil {
			defer rows.Close()
			for rows.Next() {
				var row platformRevenueRawAudit
				if rows.Scan(&row.TenantID, &row.TenantName, &row.TenantSlug, &row.Action, &row.Detail, &row.CreatedAt) == nil {
					rawAudits = append(rawAudits, row)
				}
			}
		}
	}

	allOrders := aggregatePlatformRevenueOrders(rawAudits, catalogPrices)

	if ordersOnly {
		filteredOrders := make([]platformRevenueOrderItem, 0, len(allOrders))
		for _, ord := range allOrders {
			if statusFilter != "ALL" && ord.Status != statusFilter {
				continue
			}
			if planFilter != "ALL" && ord.Plan != planFilter {
				continue
			}
			if q != "" {
				haystack := strings.ToLower(strings.Join([]string{
					ord.MchOrderNo, ord.OrderNo, ord.TenantName, ord.TenantSlug, ord.TxHash, ord.Plan,
				}, " "))
				if !strings.Contains(haystack, q) {
					continue
				}
			}
			filteredOrders = append(filteredOrders, ord)
		}
		totalFiltered := len(filteredOrders)
		paged := []platformRevenueOrderItem{}
		if offset < totalFiltered {
			end := offset + limit
			if end > totalFiltered {
				end = totalFiltered
			}
			paged = filteredOrders[offset:end]
		}
		respond(w, http.StatusOK, map[string]any{
			"days": days,
			"orders": map[string]any{
				"items":  paged,
				"total":  totalFiltered,
				"limit":  limit,
				"offset": offset,
			},
		})
		return
	}

	bjLoc := time.FixedZone("CST", 8*3600)
	nowBJ := time.Now().In(bjLoc)
	todayKey := nowBJ.Format("2006-01-02")
	monthKey := nowBJ.Format("2006-01")

	var totalRevenue, todayRevenue, monthRevenue float64
	var paidCount, pendingCount int
	convertedTenantSet := make(map[string]struct{})
	dailyMap := make(map[string]*platformRevenueTrendPoint)
	monthlyMap := make(map[string]*platformRevenueTrendPoint)
	planMap := map[string]*platformRevenuePlanStat{
		"STARTER":    {Plan: "STARTER", Label: "云托管月付版（$29/月）"},
		"GROWTH":     {Plan: "GROWTH", Label: "云托管年付版（$299/年）"},
		"ENTERPRISE": {Plan: "ENTERPRISE", Label: "私有化部署版（$1,499/年）"},
	}

	// 初始化最近 N 天与最近 12 个月的时间桶，确保无成交日也有真实零值刻度。
	for i := days - 1; i >= 0; i-- {
		k := nowBJ.AddDate(0, 0, -i).Format("2006-01-02")
		dailyMap[k] = &platformRevenueTrendPoint{Bucket: k}
	}
	for i := 11; i >= 0; i-- {
		k := time.Date(nowBJ.Year(), nowBJ.Month(), 1, 0, 0, 0, 0, bjLoc).AddDate(0, -i, 0).Format("2006-01")
		monthlyMap[k] = &platformRevenueTrendPoint{Bucket: k}
	}

	filteredOrders := make([]platformRevenueOrderItem, 0, len(allOrders))
	for _, ord := range allOrders {
		if ord.Status == "PAID" {
			paidCount++
			totalRevenue = roundUSD(totalRevenue + ord.AmountUSD)
			if ord.TenantID != "" {
				convertedTenantSet[ord.TenantID] = struct{}{}
			}
			ts := ord.CreatedAt
			if ord.PaidAt != nil {
				ts = *ord.PaidAt
			}
			bj := ts.In(bjLoc)
			dKey := bj.Format("2006-01-02")
			mKey := bj.Format("2006-01")
			if dKey == todayKey {
				todayRevenue = roundUSD(todayRevenue + ord.AmountUSD)
			}
			if mKey == monthKey {
				monthRevenue = roundUSD(monthRevenue + ord.AmountUSD)
			}
			if dp, ok := dailyMap[dKey]; ok {
				dp.Orders++
				dp.RevenueUSD = roundUSD(dp.RevenueUSD + ord.AmountUSD)
			}
			if mp, ok := monthlyMap[mKey]; ok {
				mp.Orders++
				mp.RevenueUSD = roundUSD(mp.RevenueUSD + ord.AmountUSD)
			}
			if ps, ok := planMap[ord.Plan]; ok {
				ps.Orders++
				ps.RevenueUSD = roundUSD(ps.RevenueUSD + ord.AmountUSD)
			}
		} else {
			pendingCount++
		}

		if statusFilter != "ALL" && ord.Status != statusFilter {
			continue
		}
		if planFilter != "ALL" && ord.Plan != planFilter {
			continue
		}
		if q != "" {
			haystack := strings.ToLower(strings.Join([]string{
				ord.MchOrderNo, ord.OrderNo, ord.TenantName, ord.TenantSlug, ord.TxHash, ord.Plan,
			}, " "))
			if !strings.Contains(haystack, q) {
				continue
			}
		}
		filteredOrders = append(filteredOrders, ord)
	}

	dailyTrend := make([]platformRevenueTrendPoint, 0, len(dailyMap))
	for _, p := range dailyMap {
		dailyTrend = append(dailyTrend, *p)
	}
	sort.Slice(dailyTrend, func(i, j int) bool { return dailyTrend[i].Bucket < dailyTrend[j].Bucket })

	monthlyTrend := make([]platformRevenueTrendPoint, 0, len(monthlyMap))
	for _, p := range monthlyMap {
		monthlyTrend = append(monthlyTrend, *p)
	}
	sort.Slice(monthlyTrend, func(i, j int) bool { return monthlyTrend[i].Bucket < monthlyTrend[j].Bucket })

	planBreakdown := make([]platformRevenuePlanStat, 0, 3)
	for _, key := range []string{"STARTER", "GROWTH", "ENTERPRISE"} {
		ps := planMap[key]
		if totalRevenue > 0 {
			ps.SharePct = roundUSD(ps.RevenueUSD * 100 / totalRevenue)
		}
		planBreakdown = append(planBreakdown, *ps)
	}

	// 统计租户总数、试用转化率与真实注册渠道分布。
	var totalTenants, trialTenants int
	channelCounts := map[string]int{
		"google":   0,
		"telegram": 0,
		"email":    0,
		"admin":    0,
	}
	if a.db != nil {
		_ = a.db.QueryRow(r.Context(), `select count(*)::int from tenant`).Scan(&totalTenants)
		_ = a.db.QueryRow(r.Context(), `select count(*)::int from tenant_subscription where plan = 'TRIAL'`).Scan(&trialTenants)

		// 结合每个租户最早一条注册审计动作归类渠道；未命中自助注册审计的归入「超管后台开通」。
		chRows, err := a.db.Query(r.Context(), `
			select t.id,
			       coalesce(s.action, ''),
			       coalesce(s.auth_provider, ''),
			       coalesce(s.email, '')
			  from tenant t
			  left join lateral (
			      select a.action,
			             coalesce(a.detail->>'authProvider', '') as auth_provider,
			             coalesce(a.detail->>'email', a.detail->>'googleEmail', a.detail->>'telegramAccount', '') as email
			        from audit_log a
			       where a.tenant_id = t.id
			         and a.action in ('tenant.self_signup', 'agent.sso_signup')
			       order by a.created_at asc
			       limit 1
			  ) s on true`)
		if err == nil {
			defer chRows.Close()
			for chRows.Next() {
				var tid uuid.UUID
				var action, authProvider, email string
				if chRows.Scan(&tid, &action, &authProvider, &email) != nil {
					continue
				}
				switch action {
				case "agent.sso_signup":
					if isTelegramSSOIdentity(authProvider, "", email) {
						channelCounts["telegram"]++
					} else {
						channelCounts["google"]++
					}
				case "tenant.self_signup":
					channelCounts["email"]++
				default:
					channelCounts["admin"]++
				}
			}
		}
	}

	conversionRate := 0.0
	if totalTenants > 0 {
		conversionRate = roundUSD(float64(len(convertedTenantSet)) * 100 / float64(totalTenants))
	}

	channelMeta := []struct {
		Key   string
		Label string
	}{
		{"google", "Google 一键注册"},
		{"telegram", "Telegram 一键注册"},
		{"email", "邮箱自助注册"},
		{"admin", "超管后台开通"},
	}
	signupChannels := make([]platformSignupChannelStat, 0, len(channelMeta))
	for _, cm := range channelMeta {
		cnt := channelCounts[cm.Key]
		share := 0.0
		if totalTenants > 0 {
			share = roundUSD(float64(cnt) * 100 / float64(totalTenants))
		}
		signupChannels = append(signupChannels, platformSignupChannelStat{
			Channel:  cm.Key,
			Label:    cm.Label,
			Tenants:  cnt,
			SharePct: share,
		})
	}

	totalFiltered := len(filteredOrders)
	paged := []platformRevenueOrderItem{}
	if offset < totalFiltered {
		end := offset + limit
		if end > totalFiltered {
			end = totalFiltered
		}
		paged = filteredOrders[offset:end]
	}

	respond(w, http.StatusOK, map[string]any{
		"days": days,
		"summary": map[string]any{
			"totalRevenueUsd":     totalRevenue,
			"todayRevenueUsd":     todayRevenue,
			"monthRevenueUsd":     monthRevenue,
			"paidOrdersCount":     paidCount,
			"pendingOrdersCount":  pendingCount,
			"totalTenants":        totalTenants,
			"trialTenants":        trialTenants,
			"convertedTenants":    len(convertedTenantSet),
			"trialConversionRate": conversionRate,
		},
		"dailyTrend":     dailyTrend,
		"monthlyTrend":   monthlyTrend,
		"planBreakdown":  planBreakdown,
		"signupChannels": signupChannels,
		"orders": map[string]any{
			"items":  paged,
			"total":  totalFiltered,
			"limit":  limit,
			"offset": offset,
		},
	})
}
