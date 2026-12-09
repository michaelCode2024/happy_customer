package server

import (
	"context"
	"encoding/json"
	"errors"
	"net"
	"net/http"
	"net/url"
	"strings"
	"time"

	"github.com/google/uuid"
)

// turnstileVerifyURL 为 Cloudflare Turnstile 官方服务端核验接口地址。
var turnstileVerifyURL = "https://challenges.cloudflare.com/turnstile/v0/siteverify"

// inboxRequiresTurnstile 判断指定客服入口是否启用了 Turnstile 人机校验。
// 仅当站点密钥、服务端密钥、域名白名单均已配置且入口标识命中保护名单时返回 true。
func (a *API) inboxRequiresTurnstile(publicKey string) bool {
	if strings.TrimSpace(a.cfg.Turnstile.SiteKey) == "" ||
		strings.TrimSpace(a.cfg.Turnstile.Secret) == "" ||
		len(a.cfg.Turnstile.Hostnames) == 0 {
		return false
	}
	target := strings.ToLower(strings.TrimSpace(publicKey))
	if target == "" {
		return false
	}
	for _, key := range a.cfg.Turnstile.InboxKeys {
		if strings.ToLower(strings.TrimSpace(key)) == target {
			return true
		}
	}
	return false
}

// turnstileSiteKeyForInbox 返回下发给访客挂件的 Turnstile SiteKey；未启用保护的入口返回空字符串。
func (a *API) turnstileSiteKeyForInbox(publicKey string) string {
	if !a.inboxRequiresTurnstile(publicKey) {
		return ""
	}
	return strings.TrimSpace(a.cfg.Turnstile.SiteKey)
}

// visitorHasVerifiedIdentity 检查访客是否已绑定业务后端签发的实名 external_id，实名访客免除人机挑战。
func (a *API) visitorHasVerifiedIdentity(ctx context.Context, visitorID uuid.UUID) bool {
	var verified bool
	err := a.db.QueryRow(ctx, `select coalesce(btrim(external_id), '') <> '' from visitor where id = $1`, visitorID).Scan(&verified)
	return err == nil && verified
}

// extractWidgetClientIP 从请求头中提取真实访客 IP，优先读取 Cloudflare 透传头。
func extractWidgetClientIP(r *http.Request) string {
	if cfIP := strings.TrimSpace(r.Header.Get("CF-Connecting-IP")); cfIP != "" {
		return cfIP
	}
	if xff := strings.TrimSpace(r.Header.Get("X-Forwarded-For")); xff != "" {
		first := strings.TrimSpace(strings.Split(xff, ",")[0])
		if first != "" {
			return first
		}
	}
	host, _, err := net.SplitHostPort(strings.TrimSpace(r.RemoteAddr))
	if err == nil && host != "" {
		return host
	}
	return strings.TrimSpace(r.RemoteAddr)
}

var turnstileHTTPClient = &http.Client{Timeout: 10 * time.Second}

// verifyTurnstileToken 向 Cloudflare Turnstile 校验一次性人机令牌，校验动作名与白名单域名，异常时默认拒绝。
func (a *API) verifyTurnstileToken(ctx context.Context, r *http.Request, token, expectedAction string) error {
	trimmed := strings.TrimSpace(token)
	if trimmed == "" || len(trimmed) > 2048 {
		return errors.New("turnstile token missing or invalid length")
	}
	form := url.Values{}
	form.Set("secret", strings.TrimSpace(a.cfg.Turnstile.Secret))
	form.Set("response", trimmed)
	if ip := extractWidgetClientIP(r); ip != "" {
		form.Set("remoteip", ip)
	}

	req, err := http.NewRequestWithContext(ctx, http.MethodPost, turnstileVerifyURL, strings.NewReader(form.Encode()))
	if err != nil {
		return err
	}
	req.Header.Set("Content-Type", "application/x-www-form-urlencoded")

	resp, err := turnstileHTTPClient.Do(req)
	if err != nil {
		return err
	}
	defer resp.Body.Close()

	if resp.StatusCode < 200 || resp.StatusCode >= 300 {
		return errors.New("turnstile siteverify non-2xx")
	}

	var result struct {
		Success  bool   `json:"success"`
		Action   string `json:"action"`
		Hostname string `json:"hostname"`
	}
	if err := json.NewDecoder(resp.Body).Decode(&result); err != nil {
		return err
	}
	if !result.Success || result.Action != expectedAction {
		return errors.New("turnstile verification rejected")
	}
	verifiedHost := strings.ToLower(strings.TrimSpace(result.Hostname))
	if verifiedHost == "" {
		return errors.New("turnstile hostname missing")
	}
	for _, allowed := range a.cfg.Turnstile.Hostnames {
		if strings.ToLower(strings.TrimSpace(allowed)) == verifiedHost {
			return nil
		}
	}
	return errors.New("turnstile hostname not allowed")
}
