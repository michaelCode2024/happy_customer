package server

import (
	"context"
	"encoding/json"
	"net/http"
	"strings"
	"sync"
	"time"

	"github.com/google/uuid"

	"github.com/tongyu/tongyu/internal/auth"
)

// platformAnnouncement 描述 KeenChat 平台超管可动态发布与上下架的系统公告或活动横幅。
type platformAnnouncement struct {
	ID          string    `json:"id"`
	Title       string    `json:"title"`
	Content     string    `json:"content"`
	Level       string    `json:"level"`
	DisplayMode string    `json:"displayMode"`
	LinkURL     string    `json:"linkUrl"`
	LinkText    string    `json:"linkText"`
	Enabled     bool      `json:"enabled"`
	UpdatedAt   time.Time `json:"updatedAt"`
}

// normalizeAnnouncementDisplayMode 规范化公告展示模式，仅允许 popup、banner 或 both，默认返回 popup。
func normalizeAnnouncementDisplayMode(raw string) string {
	switch strings.ToLower(strings.TrimSpace(raw)) {
	case "banner", "both", "popup":
		return strings.ToLower(strings.TrimSpace(raw))
	default:
		return "popup"
	}
}

var (
	platformAnnTableOnce sync.Once
	publicAnnCacheMu     sync.RWMutex
	publicAnnCacheItems  []platformAnnouncement
	publicAnnCacheExp    time.Time
)

func invalidatePublicAnnouncementsCache() {
	publicAnnCacheMu.Lock()
	publicAnnCacheExp = time.Time{}
	publicAnnCacheItems = nil
	publicAnnCacheMu.Unlock()
}

func (a *API) ensurePlatformAnnouncementsTable(ctx context.Context) error {
	if a.db == nil {
		return nil
	}
	var initErr error
	platformAnnTableOnce.Do(func() {
		_, err := a.db.Exec(ctx, `
			CREATE TABLE IF NOT EXISTS platform_announcements (
				id TEXT PRIMARY KEY,
				title TEXT NOT NULL,
				content TEXT NOT NULL,
				level TEXT NOT NULL DEFAULT 'promo',
				display_mode TEXT NOT NULL DEFAULT 'popup',
				link_url TEXT NOT NULL DEFAULT '',
				link_text TEXT NOT NULL DEFAULT '',
				enabled BOOLEAN NOT NULL DEFAULT true,
				updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
			)
		`)
		if err != nil {
			initErr = err
			return
		}
		_, _ = a.db.Exec(ctx, `ALTER TABLE platform_announcements ADD COLUMN IF NOT EXISTS display_mode TEXT NOT NULL DEFAULT 'popup'`)
		var count int
		if err := a.db.QueryRow(ctx, `SELECT count(*) FROM platform_announcements`).Scan(&count); err == nil && count == 0 {
			_, _ = a.db.Exec(ctx, `
				INSERT INTO platform_announcements (id, title, content, level, display_mode, link_url, link_text, enabled)
				VALUES ($1, $2, $3, $4, $5, $6, $7, true)
				ON CONFLICT (id) DO NOTHING
			`,
				"ann_yearend_trial",
				"年末活动 · 至12月31日",
				"新老商家同享 7 天全功能免费试用 · 云托管 29U/月 · 299U/年 · 私有部署 1,499U/年",
				"promo",
				"popup",
				"/console/?surface=agent",
				"立即免费试用 ›",
			)
		}
	})
	return initErr
}

func (a *API) listAnnouncementsFromDB(ctx context.Context, onlyEnabled bool) ([]platformAnnouncement, error) {
	if err := a.ensurePlatformAnnouncementsTable(ctx); err != nil {
		return nil, err
	}
	query := `SELECT id, title, content, level, coalesce(display_mode, 'popup'), link_url, link_text, enabled, updated_at FROM platform_announcements`
	if onlyEnabled {
		query += ` WHERE enabled = true`
	}
	query += ` ORDER BY updated_at DESC`
	rows, err := a.db.Query(ctx, query)
	if err != nil {
		return nil, err
	}
	defer rows.Close()

	out := make([]platformAnnouncement, 0)
	for rows.Next() {
		var item platformAnnouncement
		if err := rows.Scan(&item.ID, &item.Title, &item.Content, &item.Level, &item.DisplayMode, &item.LinkURL, &item.LinkText, &item.Enabled, &item.UpdatedAt); err != nil {
			return nil, err
		}
		item.DisplayMode = normalizeAnnouncementDisplayMode(item.DisplayMode)
		out = append(out, item)
	}
	return out, rows.Err()
}

// publicAnnouncements 返回 KeenChat 官网展示用的已启用系统公告列表（带 30 秒内存短缓存，避免高频刷新直击数据库）。
func (a *API) publicAnnouncements(w http.ResponseWriter, r *http.Request) {
	now := time.Now()
	publicAnnCacheMu.RLock()
	if publicAnnCacheItems != nil && now.Before(publicAnnCacheExp) {
		cached := publicAnnCacheItems
		publicAnnCacheMu.RUnlock()
		w.Header().Set("Cache-Control", "no-store")
		respond(w, http.StatusOK, map[string]any{"items": cached})
		return
	}
	publicAnnCacheMu.RUnlock()

	items, err := a.listAnnouncementsFromDB(r.Context(), true)
	if err != nil {
		respond(w, http.StatusOK, map[string]any{"items": []platformAnnouncement{}})
		return
	}
	publicAnnCacheMu.Lock()
	publicAnnCacheItems = items
	publicAnnCacheExp = now.Add(30 * time.Second)
	publicAnnCacheMu.Unlock()
	w.Header().Set("Cache-Control", "no-store")
	respond(w, http.StatusOK, map[string]any{"items": items})
}

// platformAnnouncementsList 返回超管台全部公告列表（含已停用记录）。
func (a *API) platformAnnouncementsList(w http.ResponseWriter, r *http.Request, _ auth.Principal) {
	items, err := a.listAnnouncementsFromDB(r.Context(), false)
	if err != nil {
		failCode(w, http.StatusInternalServerError, "DB_ERROR", "读取系统公告失败")
		return
	}
	respond(w, http.StatusOK, map[string]any{"items": items})
}

// platformAnnouncementsSave 新增或更新 KeenChat 平台系统公告。
func (a *API) platformAnnouncementsSave(w http.ResponseWriter, r *http.Request, _ auth.Principal) {
	if err := a.ensurePlatformAnnouncementsTable(r.Context()); err != nil {
		failCode(w, http.StatusInternalServerError, "DB_ERROR", "初始化公告表失败")
		return
	}
	var req struct {
		ID          string `json:"id"`
		Title       string `json:"title"`
		Content     string `json:"content"`
		Level       string `json:"level"`
		DisplayMode string `json:"displayMode"`
		LinkURL     string `json:"linkUrl"`
		LinkText    string `json:"linkText"`
		Enabled     *bool  `json:"enabled"`
	}
	if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
		failCode(w, http.StatusBadRequest, "INVALID_JSON", "请求参数格式不正确")
		return
	}
	title := strings.TrimSpace(req.Title)
	content := strings.TrimSpace(req.Content)
	if title == "" || content == "" {
		failCode(w, http.StatusBadRequest, "VALIDATION_ERROR", "公告标题与正文不能为空")
		return
	}
	level := strings.TrimSpace(req.Level)
	if level != "promo" && level != "info" && level != "warn" {
		level = "info"
	}
	displayMode := normalizeAnnouncementDisplayMode(req.DisplayMode)
	id := strings.TrimSpace(req.ID)
	if id == "" {
		id = "ann_" + uuid.NewString()[:8]
	}
	enabled := true
	if req.Enabled != nil {
		enabled = *req.Enabled
	}
	_, err := a.db.Exec(r.Context(), `
		INSERT INTO platform_announcements (id, title, content, level, display_mode, link_url, link_text, enabled, updated_at)
		VALUES ($1, $2, $3, $4, $5, $6, $7, $8, now())
		ON CONFLICT (id) DO UPDATE SET
			title = EXCLUDED.title,
			content = EXCLUDED.content,
			level = EXCLUDED.level,
			display_mode = EXCLUDED.display_mode,
			link_url = EXCLUDED.link_url,
			link_text = EXCLUDED.link_text,
			enabled = EXCLUDED.enabled,
			updated_at = now()
	`, id, title, content, level, displayMode, strings.TrimSpace(req.LinkURL), strings.TrimSpace(req.LinkText), enabled)
	if err != nil {
		failCode(w, http.StatusInternalServerError, "DB_ERROR", "保存公告失败")
		return
	}
	invalidatePublicAnnouncementsCache()
	respond(w, http.StatusOK, map[string]any{"ok": true, "id": id})
}

// platformAnnouncementsToggle 快速切换指定公告的启用/停用状态。
func (a *API) platformAnnouncementsToggle(w http.ResponseWriter, r *http.Request, _ auth.Principal) {
	id := strings.TrimSpace(r.PathValue("id"))
	if id == "" {
		failCode(w, http.StatusBadRequest, "INVALID_ID", "缺少公告 ID")
		return
	}
	var req struct {
		Enabled bool `json:"enabled"`
	}
	if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
		failCode(w, http.StatusBadRequest, "INVALID_JSON", "请求参数格式不正确")
		return
	}
	if err := a.ensurePlatformAnnouncementsTable(r.Context()); err != nil {
		failCode(w, http.StatusInternalServerError, "DB_ERROR", "初始化公告表失败")
		return
	}
	_, err := a.db.Exec(r.Context(), `UPDATE platform_announcements SET enabled = $2, updated_at = now() WHERE id = $1`, id, req.Enabled)
	if err != nil {
		failCode(w, http.StatusInternalServerError, "DB_ERROR", "更新公告状态失败")
		return
	}
	invalidatePublicAnnouncementsCache()
	respond(w, http.StatusOK, map[string]any{"ok": true})
}

// platformAnnouncementsDelete 删除指定 KeenChat 平台公告。
func (a *API) platformAnnouncementsDelete(w http.ResponseWriter, r *http.Request, _ auth.Principal) {
	id := strings.TrimSpace(r.PathValue("id"))
	if id == "" {
		failCode(w, http.StatusBadRequest, "INVALID_ID", "缺少公告 ID")
		return
	}
	if err := a.ensurePlatformAnnouncementsTable(r.Context()); err != nil {
		failCode(w, http.StatusInternalServerError, "DB_ERROR", "初始化公告表失败")
		return
	}
	_, err := a.db.Exec(r.Context(), `DELETE FROM platform_announcements WHERE id = $1`, id)
	if err != nil {
		failCode(w, http.StatusInternalServerError, "DB_ERROR", "删除公告失败")
		return
	}
	invalidatePublicAnnouncementsCache()
	respond(w, http.StatusOK, map[string]any{"ok": true})
}
