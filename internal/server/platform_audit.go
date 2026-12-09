package server

import (
	"bytes"
	"context"
	"encoding/json"
	"fmt"
	"io"
	"net"
	"net/http"
	"os"
	"sort"
	"strconv"
	"strings"
	"time"

	"github.com/google/uuid"

	"github.com/tongyu/tongyu/internal/auth"
)

// defaultPulseAuditURL 为 kitspry-pulse 默认审计事件上报接口地址。
const defaultPulseAuditURL = "https://pulse.kitspry.com/api/pulse/audit"

// auditAnalyticsItem 描述跨租户安全与运营审计明细条目。
type auditAnalyticsItem struct {
	ID          string    `json:"id"`
	Source      string    `json:"source"`
	TenantID    string    `json:"tenantId"`
	TenantName  string    `json:"tenantName"`
	ActorType   string    `json:"actorType"`
	ActorLabel  string    `json:"actorLabel"`
	Action      string    `json:"action"`
	Category    string    `json:"category"`
	Severity    string    `json:"severity"`
	TargetLabel string    `json:"targetLabel"`
	IP          string    `json:"ip"`
	UserAgent   string    `json:"userAgent"`
	Summary     string    `json:"summary"`
	CreatedAt   time.Time `json:"createdAt"`
}

// auditSourceRank 描述高频来源 IP 聚合统计行。
type auditSourceRank struct {
	IP         string    `json:"ip"`
	Count      int       `json:"count"`
	RiskCount  int       `json:"riskCount"`
	LastSeenAt time.Time `json:"lastSeenAt"`
}

// auditCategoryStat 描述审计分类聚合统计行。
type auditCategoryStat struct {
	Category string `json:"category"`
	Count    int    `json:"count"`
}

// recordSecurityAudit 统一写入安全审计日志并异步非阻塞上报至 Pulse 监控中心。
//
// 数据库字段约束：tenant_id、actor_id、target_id 为可空 UUID 列，无有效 UUID 时传 nil；
// ip 为 PostgreSQL inet 列，经 net.ParseIP 校验后传入纯 IP 文本（非法或空串传 nil）；
// 其余可读上下文（actorLabel、targetLabel、category、severity、ua、summary）统一写入 detail JSONB。
func (a *API) recordSecurityAudit(
	ctx context.Context,
	tenantID *string,
	actorType, actorLabel, action, category, severity, targetLabel, clientIP, ua, detailSummary string,
) {
	if a == nil {
		return
	}
	if ctx == nil {
		ctx = context.Background()
	}

	var tenantUUID any
	var tenantIDStr string
	if tenantID != nil {
		trimmed := strings.TrimSpace(*tenantID)
		if parsed, err := uuid.Parse(trimmed); err == nil && parsed != uuid.Nil {
			tenantUUID = parsed
			tenantIDStr = parsed.String()
		}
	}

	var ipParam any
	cleanIP := ""
	if parsedIP := net.ParseIP(strings.TrimSpace(clientIP)); parsedIP != nil {
		cleanIP = parsedIP.String()
		ipParam = cleanIP
	}

	cleanCategory := normalizeAuditCategory(category, action)
	cleanSeverity := normalizeAuditSeverity(severity)
	cleanActorType := strings.TrimSpace(actorType)
	if cleanActorType == "" {
		cleanActorType = "SYSTEM"
	}

	detail := map[string]any{
		"actorLabel":  strings.TrimSpace(actorLabel),
		"targetLabel": strings.TrimSpace(targetLabel),
		"category":    cleanCategory,
		"severity":    cleanSeverity,
		"ua":          strings.TrimSpace(ua),
		"summary":     strings.TrimSpace(detailSummary),
	}
	if cleanIP != "" {
		detail["clientIp"] = cleanIP
	}
	payload, err := json.Marshal(detail)
	if err != nil {
		payload = []byte("{}")
	}

	if a.db != nil {
		dbCtx, cancel := context.WithTimeout(context.WithoutCancel(ctx), 3*time.Second)
		defer cancel()
		if _, err := a.db.Exec(dbCtx, `
			insert into audit_log(id, tenant_id, actor_type, actor_id, action, target_type, target_id, ip, detail)
			values($1, $2, $3, $4, $5, $6, $7, $8::inet, $9::jsonb)`,
			uuid.New(), tenantUUID, cleanActorType, nil, strings.TrimSpace(action),
			nullable(cleanCategory), nil, ipParam, payload,
		); err != nil && a.logger != nil {
			a.logger.Warn("record security audit failed", "action", action, "error", err)
		}
	}

	a.postPulseAuditAsync(map[string]any{
		"site":        "chat.kitspry.com",
		"tenantId":    tenantIDStr,
		"actorType":   cleanActorType,
		"actorLabel":  strings.TrimSpace(actorLabel),
		"action":      strings.TrimSpace(action),
		"category":    cleanCategory,
		"severity":    cleanSeverity,
		"targetLabel": strings.TrimSpace(targetLabel),
		"ip":          cleanIP,
		"ua":          strings.TrimSpace(ua),
		"summary":     strings.TrimSpace(detailSummary),
		"occurredAt":  time.Now().UTC().Format(time.RFC3339),
	})
}

// mirrorAuditToPulse 将关键业务审计事件异步镜像上报至 Pulse，不阻塞业务主流程。
func (a *API) mirrorAuditToPulse(tenantID uuid.UUID, actorType, action, targetType string, detail map[string]any) {
	if a == nil {
		return
	}
	switch action {
	case "tenant.self_signup", "agent.sso_signup", "checkout.paid", "tenant.create", "tenant.update", "tenant.owner_reset":
	default:
		return
	}

	actorLabel := ""
	targetLabel := targetType
	clientIP := ""
	ua := ""
	summary := action
	if detail != nil {
		if v, ok := detail["email"].(string); ok && strings.TrimSpace(v) != "" {
			actorLabel = strings.TrimSpace(v)
		} else if v, ok := detail["googleEmail"].(string); ok && strings.TrimSpace(v) != "" {
			actorLabel = strings.TrimSpace(v)
		}
		if v, ok := detail["slug"].(string); ok && strings.TrimSpace(v) != "" {
			targetLabel = strings.TrimSpace(v)
		} else if v, ok := detail["mchOrderNo"].(string); ok && strings.TrimSpace(v) != "" {
			targetLabel = strings.TrimSpace(v)
		}
		if v, ok := detail["clientIp"].(string); ok {
			clientIP = strings.TrimSpace(v)
		}
		if v, ok := detail["userAgent"].(string); ok {
			ua = strings.TrimSpace(v)
		}
		if action == "checkout.paid" {
			plan, _ := detail["plan"].(string)
			coin, _ := detail["coin"].(string)
			amount, _ := detail["actualAmount"].(string)
			summary = strings.TrimSpace(fmt.Sprintf("订阅支付到账 %s %s %s", plan, amount, coin))
		} else if action == "tenant.self_signup" || action == "agent.sso_signup" {
			summary = "新租户自助开通体验空间"
		}
	}

	tenantStr := ""
	if tenantID != uuid.Nil {
		tenantStr = tenantID.String()
	}

	a.postPulseAuditAsync(map[string]any{
		"site":        "chat.kitspry.com",
		"tenantId":    tenantStr,
		"actorType":   strings.TrimSpace(actorType),
		"actorLabel":  actorLabel,
		"action":      action,
		"category":    normalizeAuditCategory("", action),
		"severity":    "info",
		"targetLabel": targetLabel,
		"ip":          clientIP,
		"ua":          ua,
		"summary":     summary,
		"occurredAt":  time.Now().UTC().Format(time.RFC3339),
	})
}

// postPulseAuditAsync 启动后台协程（超时 3 秒）向 Pulse 上报审计事件，无密钥或请求失败时静默降级。
func (a *API) postPulseAuditAsync(payload map[string]any) {
	if a == nil {
		return
	}
	pulseKey := strings.TrimSpace(os.Getenv("PULSE_API_KEY"))
	opsKey := strings.TrimSpace(os.Getenv("OPS_BRIDGE_KEY"))
	bridgeSecret := firstNonEmpty(
		strings.TrimSpace(a.cfg.Telegram.OpsBridgeSecret),
		strings.TrimSpace(os.Getenv("OPS_BRIDGE_SECRET")),
		opsKey,
	)
	authToken := firstNonEmpty(pulseKey, opsKey, bridgeSecret)
	if authToken == "" {
		return
	}
	endpoint := firstNonEmpty(strings.TrimSpace(os.Getenv("PULSE_AUDIT_URL")), defaultPulseAuditURL)

	raw, err := json.Marshal(payload)
	if err != nil {
		return
	}

	go func() {
		ctx, cancel := context.WithTimeout(context.Background(), 3*time.Second)
		defer cancel()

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
				a.logger.Warn("pulse audit post failed", "error", err)
			}
			return
		}
		defer resp.Body.Close()
		_, _ = io.Copy(io.Discard, io.LimitReader(resp.Body, 4096))
	}()
}

// platformAuditAnalytics 聚合查询全局审计日志、额度变更记录与失败 Webhook 投递，
// 输出 KPI 指标、高频来源 IP 排行、分类统计及完整明细供平台超管台分析。
func (a *API) platformAuditAnalytics(w http.ResponseWriter, r *http.Request, _ auth.Principal) {
	days := 7
	if rawDays := strings.TrimSpace(r.URL.Query().Get("days")); rawDays != "" {
		if parsed, err := strconv.Atoi(rawDays); err == nil {
			if parsed == 1 || parsed == 7 || parsed == 30 {
				days = parsed
			} else if parsed > 0 && parsed <= 90 {
				days = parsed
			}
		}
	}
	categoryFilter := strings.ToLower(strings.TrimSpace(r.URL.Query().Get("category")))
	queryFilter := strings.ToLower(strings.TrimSpace(r.URL.Query().Get("q")))
	since := time.Now().UTC().Add(-time.Duration(days) * 24 * time.Hour)

	allItems := make([]auditAnalyticsItem, 0, 128)

	// 1. 查询全局 audit_log（跨租户与平台级安全事件）
	auditRows, err := a.db.Query(r.Context(), `
		select a.id::text,
		       coalesce(a.tenant_id::text, ''),
		       coalesce(t.name, ''),
		       a.actor_type,
		       a.action,
		       coalesce(host(a.ip), a.detail->>'clientIp', ''),
		       coalesce(a.detail->>'actorLabel', a.detail->>'email', a.detail->>'googleEmail', ''),
		       coalesce(a.detail->>'targetLabel', a.detail->>'slug', a.detail->>'mchOrderNo', a.target_type, ''),
		       coalesce(a.detail->>'category', ''),
		       coalesce(a.detail->>'severity', ''),
		       coalesce(a.detail->>'ua', a.detail->>'userAgent', ''),
		       coalesce(a.detail->>'summary', ''),
		       a.detail::text,
		       a.created_at
		  from audit_log a
		  left join tenant t on t.id = a.tenant_id
		 where a.created_at >= $1
		 order by a.created_at desc
		 limit 5000`, since)
	if err == nil {
		defer auditRows.Close()
		for auditRows.Next() {
			var id, tenantID, tenantName, actorType, action, ip, actorLabel, targetLabel, cat, sev, ua, summary, detailRaw string
			var createdAt time.Time
			if auditRows.Scan(&id, &tenantID, &tenantName, &actorType, &action, &ip, &actorLabel, &targetLabel, &cat, &sev, &ua, &summary, &detailRaw, &createdAt) != nil {
				continue
			}
			resolvedCat := normalizeAuditCategory(cat, action)
			resolvedSev := normalizeAuditSeverity(sev)
			if sev == "" {
				if resolvedCat == "risk" || resolvedCat == "anomaly" {
					resolvedSev = "warn"
				}
			}
			if summary == "" {
				summary = summarizeAuditDetail(action, detailRaw)
			}
			allItems = append(allItems, auditAnalyticsItem{
				ID:          id,
				Source:      "audit_log",
				TenantID:    tenantID,
				TenantName:  tenantName,
				ActorType:   actorType,
				ActorLabel:  actorLabel,
				Action:      action,
				Category:    resolvedCat,
				Severity:    resolvedSev,
				TargetLabel: targetLabel,
				IP:          ip,
				UserAgent:   ua,
				Summary:     summary,
				CreatedAt:   createdAt,
			})
		}
	}

	// 2. 查询超管额度调整记录 quota_adjustment
	quotaRows, err := a.db.Query(r.Context(), `
		select q.id::text,
		       q.tenant_id::text,
		       coalesce(t.name, ''),
		       coalesce(pa.email, pa.display_name, 'PLATFORM'),
		       q.mode,
		       q.reason,
		       q.created_at
		  from quota_adjustment q
		  left join tenant t on t.id = q.tenant_id
		  left join platform_admin pa on pa.id = q.actor_id
		 where q.created_at >= $1
		 order by q.created_at desc
		 limit 1000`, since)
	if err == nil {
		defer quotaRows.Close()
		for quotaRows.Next() {
			var id, tenantID, tenantName, actorLabel, mode, reason string
			var createdAt time.Time
			if quotaRows.Scan(&id, &tenantID, &tenantName, &actorLabel, &mode, &reason, &createdAt) != nil {
				continue
			}
			allItems = append(allItems, auditAnalyticsItem{
				ID:          "qa-" + id,
				Source:      "quota_adjustment",
				TenantID:    tenantID,
				TenantName:  tenantName,
				ActorType:   "PLATFORM",
				ActorLabel:  actorLabel,
				Action:      "quota." + strings.ToLower(strings.TrimSpace(mode)),
				Category:    "admin",
				Severity:    "info",
				TargetLabel: tenantName,
				Summary:     reason,
				CreatedAt:   createdAt,
			})
		}
	}

	// 3. 查询失败的 Webhook 投递记录 webhook_delivery
	whRows, err := a.db.Query(r.Context(), `
		select w.id::text,
		       w.tenant_id::text,
		       coalesce(t.name, ''),
		       w.event_type,
		       coalesce(w.last_error, ''),
		       coalesce(w.response_status, 0),
		       w.attempts,
		       w.created_at
		  from webhook_delivery w
		  left join tenant t on t.id = w.tenant_id
		 where w.status = 'FAILED'
		   and w.created_at >= $1
		 order by w.created_at desc
		 limit 1000`, since)
	if err == nil {
		defer whRows.Close()
		for whRows.Next() {
			var id, tenantID, tenantName, eventType, lastErr string
			var respStatus, attempts int
			var createdAt time.Time
			if whRows.Scan(&id, &tenantID, &tenantName, &eventType, &lastErr, &respStatus, &attempts, &createdAt) != nil {
				continue
			}
			summary := fmt.Sprintf("Webhook %s 投递失败（尝试 %d 次，HTTP %d）：%s", eventType, attempts, respStatus, lastErr)
			allItems = append(allItems, auditAnalyticsItem{
				ID:          "wh-" + id,
				Source:      "webhook_delivery",
				TenantID:    tenantID,
				TenantName:  tenantName,
				ActorType:   "SYSTEM",
				ActorLabel:  "webhook-worker",
				Action:      "webhook.failed",
				Category:    "anomaly",
				Severity:    "warn",
				TargetLabel: eventType,
				Summary:     strings.TrimSpace(summary),
				CreatedAt:   createdAt,
			})
		}
	}

	sort.Slice(allItems, func(i, j int) bool {
		return allItems[i].CreatedAt.After(allItems[j].CreatedAt)
	})

	// 统计全局 KPI、分类计数与高频来源 IP（基于时间窗全量数据）
	var riskBlocks, authEvents, anomalies, adminOps int
	categoryCounts := map[string]int{
		"risk":    0,
		"auth":    0,
		"anomaly": 0,
		"admin":   0,
	}
	sourceMap := map[string]*auditSourceRank{}
	filtered := make([]auditAnalyticsItem, 0, 200)

	for _, item := range allItems {
		switch item.Category {
		case "risk":
			riskBlocks++
		case "auth":
			authEvents++
		case "anomaly":
			anomalies++
		default:
			adminOps++
		}
		categoryCounts[item.Category]++

		if ip := strings.TrimSpace(item.IP); ip != "" {
			rank, ok := sourceMap[ip]
			if !ok {
				rank = &auditSourceRank{IP: ip, LastSeenAt: item.CreatedAt}
				sourceMap[ip] = rank
			}
			rank.Count++
			if item.Category == "risk" || item.Category == "anomaly" {
				rank.RiskCount++
			}
			if item.CreatedAt.After(rank.LastSeenAt) {
				rank.LastSeenAt = item.CreatedAt
			}
		}

		if categoryFilter != "" && categoryFilter != "all" && item.Category != categoryFilter {
			continue
		}
		if queryFilter != "" && !matchesAuditQuery(item, queryFilter) {
			continue
		}
		filtered = append(filtered, item)
	}

	topSources := make([]auditSourceRank, 0, len(sourceMap))
	for _, rank := range sourceMap {
		topSources = append(topSources, *rank)
	}
	sort.Slice(topSources, func(i, j int) bool {
		if topSources[i].Count != topSources[j].Count {
			return topSources[i].Count > topSources[j].Count
		}
		return topSources[i].LastSeenAt.After(topSources[j].LastSeenAt)
	})
	if len(topSources) > 6 {
		topSources = topSources[:6]
	}

	byCategory := []auditCategoryStat{
		{Category: "risk", Count: categoryCounts["risk"]},
		{Category: "auth", Count: categoryCounts["auth"]},
		{Category: "anomaly", Count: categoryCounts["anomaly"]},
		{Category: "admin", Count: categoryCounts["admin"]},
	}

	respond(w, http.StatusOK, map[string]any{
		"days": days,
		"kpis": map[string]any{
			"riskBlocks":  riskBlocks,
			"authEvents":  authEvents,
			"anomalies":   anomalies,
			"adminOps":    adminOps,
			"totalEvents": len(allItems),
		},
		"topSources":    topSources,
		"byCategory":    byCategory,
		"items":         filtered,
		"totalFiltered": len(filtered),
	})
}

// normalizeAuditCategory 根据显式分类或动作名归类为 risk、auth、anomaly 或 admin。
func normalizeAuditCategory(explicit, action string) string {
	c := strings.ToLower(strings.TrimSpace(explicit))
	switch c {
	case "risk", "auth", "anomaly", "admin":
		return c
	}
	a := strings.ToLower(strings.TrimSpace(action))
	switch {
	case strings.Contains(a, "rate_limited") ||
		strings.Contains(a, "invalid_email") ||
		strings.Contains(a, "turnstile") ||
		strings.Contains(a, "forbidden") ||
		strings.Contains(a, "blocked"):
		return "risk"
	case strings.Contains(a, "login") ||
		strings.Contains(a, "password") ||
		strings.Contains(a, "sso"):
		return "auth"
	case strings.Contains(a, "failed") ||
		strings.Contains(a, "error"):
		return "anomaly"
	default:
		return "admin"
	}
}

// normalizeAuditSeverity 规范化审计严重级别，默认为 info。
func normalizeAuditSeverity(severity string) string {
	switch strings.ToLower(strings.TrimSpace(severity)) {
	case "high", "critical":
		return "high"
	case "warn", "warning", "medium":
		return "warn"
	default:
		return "info"
	}
}

// summarizeAuditDetail 为未显式提供 summary 的历史审计行生成可读摘要。
func summarizeAuditDetail(action, detailRaw string) string {
	trimmed := strings.TrimSpace(detailRaw)
	if trimmed == "" || trimmed == "{}" {
		return action
	}
	if len(trimmed) > 140 {
		return trimmed[:140] + "..."
	}
	return trimmed
}

// matchesAuditQuery 判断审计明细是否命中关键词搜索条件。
func matchesAuditQuery(item auditAnalyticsItem, q string) bool {
	fields := []string{
		item.Action,
		item.TenantName,
		item.ActorLabel,
		item.TargetLabel,
		item.IP,
		item.Summary,
		item.ActorType,
	}
	for _, f := range fields {
		if strings.Contains(strings.ToLower(f), q) {
			return true
		}
	}
	return false
}
