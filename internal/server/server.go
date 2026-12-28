package server

import (
	"bytes"
	"compress/gzip"
	"context"
	"log/slog"
	"net/http"
	"os"
	"strconv"
	"strings"
	"time"

	"github.com/google/uuid"
	"github.com/jackc/pgx/v5/pgxpool"

	"github.com/tongyu/tongyu/internal/ai"
	"github.com/tongyu/tongyu/internal/auth"
	"github.com/tongyu/tongyu/internal/checkout"
	"github.com/tongyu/tongyu/internal/config"
	"github.com/tongyu/tongyu/internal/ratelimit"
	"github.com/tongyu/tongyu/internal/realtime"
	"github.com/tongyu/tongyu/internal/storage"
	"github.com/tongyu/tongyu/internal/telegram"
	"github.com/tongyu/tongyu/internal/webhook"
)

// API carries every dependency the HTTP layer needs. Handlers are grouped by
// audience in widget.go (visitor), console.go (agent workbench), admin.go
// (tenant management), platform.go (TongYu operations) and sockets.go.
type API struct {
	cfg        config.Config
	db         *pgxpool.Pool
	tokens     *auth.TokenService
	authn      *auth.Authenticator
	hub        *realtime.Hub
	bus        *realtime.Bus
	ai         *ai.Service
	store      storage.Store
	webhooks   *webhook.Dispatcher
	telegram   *telegram.Bridge
	ops        *telegram.OpsClient
	checkout   *checkout.Client
	widgetRate *ratelimit.Limiter
	loginRate  *ratelimit.Limiter
	uploadRate *ratelimit.Limiter
	openRate   *ratelimit.Limiter
	// aiAssistRate guards the paid assistant endpoints. It is separate from the
	// other buckets because its purpose is cost control, not abuse control.
	aiAssistRate *ratelimit.Limiter
	logger       *slog.Logger
	startedAt    time.Time
	// 有新推送时立刻投递，不等下一次 3 秒扫描。
	pushNudge chan struct{}
}

func New(cfg config.Config, db *pgxpool.Pool, logger *slog.Logger) (*API, error) {
	store, err := storage.New(context.Background(), cfg.Storage)
	if err != nil {
		return nil, err
	}
	hub := realtime.NewHub(logger)
	api := &API{
		cfg:    cfg,
		db:     db,
		tokens: auth.NewTokenService(cfg.WidgetTokenKey, cfg.WidgetTokenTTL, cfg.AgentSessionTTL),
		authn:  auth.NewAuthenticator(db),
		hub:    hub,
		bus:    realtime.NewBus(db, hub, logger),
		ai: ai.NewService(db, ai.New(ai.Config{
			Provider:    cfg.AI.Provider,
			BaseURL:     cfg.AI.BaseURL,
			APIKey:      cfg.AI.APIKey,
			Model:       cfg.AI.Model,
			Temperature: cfg.AI.Temperature,
			MaxTokens:   cfg.AI.MaxTokens,
			Timeout:     cfg.AI.TimeoutSeconds,
		}), cfg.AI.ConfidenceThreshold).WithEmbeddings(
			func() *ai.EmbeddingProvider {
				if cfg.AI.EmbeddingProvider == "" || cfg.AI.APIKey == "" {
					return nil
				}
				ep := ai.NewEmbeddingProvider(
					cfg.AI.BaseURL,
					cfg.AI.APIKey,
					cfg.AI.EmbeddingModel,
				)
				if !ep.Available() {
					return nil
				}
				return ep
			}(),
		).WithTools((func() []ai.Tool {
			tmp := &API{cfg: cfg, db: db}
			return tmp.initTools()
		})()...),
		store:        store,
		webhooks:     webhook.NewDispatcher(db, cfg.Webhook.MaxAttempts, logger),
		widgetRate:   ratelimit.New(cfg.RateLimit.WidgetPerMinute, cfg.RateLimit.WidgetBurst),
		loginRate:    ratelimit.New(cfg.RateLimit.LoginPerMinute, cfg.RateLimit.LoginBurst),
		uploadRate:   ratelimit.New(cfg.RateLimit.UploadPerMinute, cfg.RateLimit.UploadBurst),
		openRate:     ratelimit.New(cfg.RateLimit.OpenPerMinute, cfg.RateLimit.OpenBurst),
		aiAssistRate: ratelimit.New(cfg.RateLimit.AssistPerMinute, cfg.RateLimit.AssistBurst),
		logger:       logger,
		startedAt:    time.Now(),
		pushNudge:    make(chan struct{}, 1),
	}
	api.telegram = telegram.NewBridge(telegram.BotCredentials{
		Enabled:       cfg.Telegram.BotToken != "" && cfg.Telegram.ChatID != "",
		BotToken:      cfg.Telegram.BotToken,
		ChatID:        cfg.Telegram.ChatID,
		WebhookSecret: cfg.Telegram.WebhookSecret,
		UseWebhook:    cfg.Telegram.UseWebhook,
		ForumTopics:   cfg.Telegram.ForumTopics,
		Bidirectional: cfg.Edition != "lite",
	}, api.handleTelegramReply, logger)
	api.ops = telegram.NewOpsClient(telegram.OpsConfig{
		BridgeURL:    cfg.Telegram.OpsBridgeURL,
		BridgeSecret: cfg.Telegram.OpsBridgeSecret,
		BotToken:     cfg.Telegram.OpsTGBotToken,
		ChatID:       cfg.Telegram.OpsTGChatID,
	}, logger)
	api.checkout = checkout.NewClient(checkout.Config{
		BaseURL:         cfg.Checkout.BaseURL,
		MerchantKey:     cfg.Checkout.MerchantKey,
		MerchantSecret:  cfg.Checkout.MerchantSecret,
		ProSourceURL:    cfg.Checkout.ProSourceURL,
		StarterPriceUSD: cfg.Checkout.StarterPriceUSD,
		GrowthPriceUSD:  cfg.Checkout.GrowthPriceUSD,
		EntPriceUSD:     cfg.Checkout.EntPriceUSD,
	})
	return api, nil
}

// Run starts the background workers (event bus, webhook retries, retention) and
// returns when ctx is cancelled.
func (a *API) Run(ctx context.Context) {
	go a.pushLoop(ctx)
	go a.bus.Start(ctx)
	go a.webhooks.Run(ctx)
	go a.telegram.Run(ctx)
	go a.retentionLoop(ctx)
	go a.receptionLoop(ctx)
	go a.idleCloseLoop(ctx)
	go a.StartGroupRoomCleanup(ctx)
	go a.opsWatcherLoop(ctx)
}

func (a *API) Handler() http.Handler {
	mux := http.NewServeMux()
	a.registerSystem(mux)
	a.registerDocs(mux)
	a.registerMobileConfig(mux)
	a.registerStatic(mux)
	a.registerWidget(mux)
	a.registerConsole(mux)
	a.registerSSO(mux)
	a.registerNotifications(mux)
	a.registerAdmin(mux)
	a.registerPlatform(mux)
	mux.HandleFunc("GET /api/v1/platform/audit-analytics", a.requirePlatform(a.platformAuditAnalytics))
	mux.HandleFunc("GET /api/v1/public/announcements", a.publicAnnouncements)
	mux.HandleFunc("GET /api/v1/platform/announcements", a.requirePlatform(a.platformAnnouncementsList))
	mux.HandleFunc("POST /api/v1/platform/announcements", a.requireSuperAdmin(a.platformAnnouncementsSave))
	mux.HandleFunc("PUT /api/v1/platform/announcements/{id}", a.requireSuperAdmin(a.platformAnnouncementsToggle))
	mux.HandleFunc("DELETE /api/v1/platform/announcements/{id}", a.requireSuperAdmin(a.platformAnnouncementsDelete))
	a.registerOpen(mux)
	a.registerMarketplace(mux)
	a.registerUploads(mux)
	a.registerGroups(mux)
	return chain(mux, middleware(a.recoverMiddleware), a.cfg.AllowedOrigins, a.gzipMiddleware, a.bodyLimit, a.metrics)
}

// gzipResponseBuffer buffers responses so bodies >= 1024 bytes can be gzip-compressed transparently.
type gzipResponseBuffer struct {
	http.ResponseWriter
	statusCode int
	buf        bytes.Buffer
}

func (g *gzipResponseBuffer) WriteHeader(code int) {
	if g.statusCode == 0 {
		g.statusCode = code
	}
}

func (g *gzipResponseBuffer) Write(p []byte) (int, error) {
	if g.statusCode == 0 {
		g.statusCode = http.StatusOK
	}
	return g.buf.Write(p)
}

// shouldCompressPath reports whether a request path is eligible for dynamic Gzip compression.
func shouldCompressPath(path string) bool {
	if path == "/" || path == "/docs" || strings.HasPrefix(path, "/docs/") ||
		strings.HasPrefix(path, "/website/") || strings.HasPrefix(path, "/api/v1/") {
		return true
	}
	return false
}

// isCompressibleContentType skips binary, image, audio/video, and event-stream payloads.
func isCompressibleContentType(ct string) bool {
	lower := strings.ToLower(strings.TrimSpace(ct))
	if lower == "" {
		return true
	}
	if strings.Contains(lower, "text/event-stream") ||
		strings.HasPrefix(lower, "image/") && !strings.Contains(lower, "svg") ||
		strings.HasPrefix(lower, "video/") ||
		strings.HasPrefix(lower, "audio/") ||
		strings.Contains(lower, "application/zip") ||
		strings.Contains(lower, "application/gzip") ||
		strings.Contains(lower, "application/octet-stream") {
		return false
	}
	return true
}

// gzipMiddleware compresses eligible responses >= 1024 bytes when the client accepts gzip.
func (a *API) gzipMiddleware(next http.Handler) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if r.Method == http.MethodHead ||
			!strings.Contains(r.Header.Get("Accept-Encoding"), "gzip") ||
			strings.EqualFold(r.Header.Get("Upgrade"), "websocket") ||
			!shouldCompressPath(r.URL.Path) {
			next.ServeHTTP(w, r)
			return
		}
		buf := &gzipResponseBuffer{ResponseWriter: w}
		next.ServeHTTP(buf, r)

		status := buf.statusCode
		if status == 0 {
			status = http.StatusOK
		}
		raw := buf.buf.Bytes()
		alreadyEncoded := w.Header().Get("Content-Encoding") != ""
		ct := w.Header().Get("Content-Type")
		if len(raw) < 1024 || alreadyEncoded || !isCompressibleContentType(ct) || status == http.StatusNoContent || status == http.StatusNotModified {
			if status != http.StatusNoContent && status != http.StatusNotModified && len(raw) > 0 {
				w.Header().Set("Content-Length", strconv.Itoa(len(raw)))
			}
			w.WriteHeader(status)
			if len(raw) > 0 {
				_, _ = w.Write(raw)
			}
			return
		}

		var compressed bytes.Buffer
		zw, err := gzip.NewWriterLevel(&compressed, gzip.DefaultCompression)
		if err != nil {
			w.WriteHeader(status)
			_, _ = w.Write(raw)
			return
		}
		_, _ = zw.Write(raw)
		_ = zw.Close()

		w.Header().Del("Content-Length")
		w.Header().Set("Content-Encoding", "gzip")
		w.Header().Add("Vary", "Accept-Encoding")
		w.Header().Set("Content-Length", strconv.Itoa(compressed.Len()))
		w.WriteHeader(status)
		_, _ = w.Write(compressed.Bytes())
	})
}

// bodyLimit keeps large uploads from being buffered by every other endpoint.
func (a *API) bodyLimit(next http.Handler) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if r.URL.Path != "/api/v1/uploads" {
			// Endpoint-specific limits (uploads) apply instead; everything else
			// is capped well below what any legitimate request needs.
			r.Body = http.MaxBytesReader(w, r.Body, 1<<20)
		}
		next.ServeHTTP(w, r)
	})
}

func (a *API) retentionLoop(ctx context.Context) {
	ticker := time.NewTicker(6 * time.Hour)
	defer ticker.Stop()
	for {
		select {
		case <-ctx.Done():
			return
		case <-ticker.C:
			if err := a.authn.DeleteExpiredSessions(ctx); err != nil && ctx.Err() == nil {
				a.logger.Warn("session cleanup failed", "error", err)
			}
			a.cleanupOrphanAttachments(ctx)
		}
	}
}

// cleanupOrphanAttachments 清理超过 24 小时仍未绑定任何消息的孤儿附件记录及底层文件，防止恶意刷上传打满磁盘。
func (a *API) cleanupOrphanAttachments(ctx context.Context) {
	rows, err := a.db.Query(ctx, `
		delete from attachment
		where message_id is null and created_at < now() - interval '24 hours'
		returning storage_key
	`)
	if err != nil {
		return
	}
	var keys []string
	for rows.Next() {
		var key string
		if rows.Scan(&key) == nil && key != "" {
			keys = append(keys, key)
		}
	}
	rows.Close()
	for _, k := range keys {
		_ = a.store.Delete(ctx, k)
	}
}

func (a *API) registerSystem(mux *http.ServeMux) {
	mux.HandleFunc("GET /health", a.health)
	mux.HandleFunc("GET /ready", a.ready)
	mux.HandleFunc("GET /api/v1/meta", a.meta)
	mux.HandleFunc("GET /api/v1/checkout/plans", a.publicCheckoutPlans)
	mux.HandleFunc("GET /api/v1/internal/ops-summary", a.internalOpsSummary)
	mux.HandleFunc("POST /api/v1/webhooks/checkout", a.checkoutWebhook)
	mux.HandleFunc("POST /api/v1/webhooks/stars-checkout", a.starsCheckoutWebhook)
	mux.HandleFunc("POST /api/v1/integrations/telegram/webhook", a.telegramGlobalWebhook)
	mux.HandleFunc("POST /api/v1/integrations/telegram/webhook/{tenantId}", a.telegramTenantWebhook)
	a.registerMetrics(mux)
}

func (a *API) health(w http.ResponseWriter, r *http.Request) {
	ctx, cancel := context.WithTimeout(r.Context(), 2*time.Second)
	defer cancel()
	if a.db.Ping(ctx) != nil {
		fail(w, http.StatusServiceUnavailable, "database unavailable")
		return
	}
	respond(w, 200, map[string]any{"status": "UP", "version": version, "uptimeSeconds": int(time.Since(a.startedAt).Seconds())})
}

func (a *API) ready(w http.ResponseWriter, r *http.Request) {
	ctx, cancel := context.WithTimeout(r.Context(), 2*time.Second)
	defer cancel()
	if a.db.Ping(ctx) != nil {
		fail(w, http.StatusServiceUnavailable, "database unavailable")
		return
	}
	ip := extractClientIP(r)
	if ip != "127.0.0.1" && ip != "::1" {
		respond(w, 200, map[string]any{"status": "READY"})
		return
	}
	respond(w, 200, map[string]any{
		"status":              "READY",
		"realtimeConnections": a.hub.Count(),
		"maxWsConnections":    a.cfg.MaxWSConnections,
		"dbMaxConns":          a.cfg.DatabaseMaxConns,
		"storage":             a.cfg.Storage.Driver,
		"ai":                  aiPublicLabel(a.ai.Available()),
		"instance":            a.bus.InstanceID(),
	})
}

// meta is public and lets the embed script discover features without an API key.
func (a *API) meta(w http.ResponseWriter, r *http.Request) {
	respond(w, 200, map[string]any{
		"product":         "TongYu",
		"productEn":       "KeenChat",
		"edition":         a.cfg.Edition,
		"version":         version,
		"time":            time.Now().UTC(),
		"aiEnabled":       a.ai.Available(),
		"telegramEnabled": a.telegram.DefaultEnabled(),
		"checkoutEnabled": a.checkout.Enabled(),
		"proSourceUrl":    a.cfg.Checkout.ProSourceURL,
		"storageMode":     a.cfg.Storage.Driver,
		"embed": map[string]any{
			"widgetJs": a.cfg.PublicBaseURL + "/widget.js",
			"h5Prefix": a.cfg.PublicBaseURL + "/h5/",
			"openApi":  a.cfg.PublicBaseURL + "/api/v1/open/",
		},
	})
}

// version is overridden at build time with -ldflags.
var version = "0.1.0-dev"

func init() {
	if value := os.Getenv("TONGYU_VERSION"); value != "" {
		version = value
	}
}

// newID is a small helper that keeps handler code readable.
func newID() uuid.UUID { return uuid.New() }

// notifyOpsAsync 异步投递统一私密运营 Telegram 卡片，不阻塞主请求与数据库事务生命周期。
func (a *API) notifyOpsAsync(alert telegram.OpsAlert) {
	if a == nil || a.ops == nil || !a.ops.Enabled() {
		return
	}
	go func() {
		ctx, cancel := context.WithTimeout(context.Background(), 10*time.Second)
		defer cancel()
		if _, err := a.ops.Notify(ctx, alert); err != nil && a.logger != nil {
			a.logger.Warn("ops telegram notify failed", "title", alert.Title, "error", err)
		}
	}()
}
