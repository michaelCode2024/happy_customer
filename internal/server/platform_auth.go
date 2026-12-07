package server

import (
	"net/http"

	"github.com/tongyu/tongyu/internal/auth"
)

// platformLogin 已停用平台超管账号密码登录，统一返回 410 引导使用 Google SSO 白名单认证。
func (a *API) platformLogin(w http.ResponseWriter, r *http.Request) {
	a.recordSecurityAudit(r.Context(), nil, "PLATFORM", "", "platform.password_login_blocked", "risk", "warn", "platform-console", extractClientIP(r), r.UserAgent(), "尝试调用已停用的超管密码登录接口")
	failCode(w, http.StatusGone, "SSO_ONLY", "平台运营台已收口为 Google 授权登录，已停用账号密码登录")
}

// platformMe 返回当前已认证平台超管的基础资料与角色信息。
func (a *API) platformMe(w http.ResponseWriter, r *http.Request, p auth.Principal) {
	a.ensureSSOAvatarSchema(r.Context())
	var email, name, avatarURL, role string
	if err := a.db.QueryRow(r.Context(), `select email,display_name,coalesce(avatar_url,''),role from platform_admin where id=$1`, p.PlatformAdminID).Scan(&email, &name, &avatarURL, &role); err != nil {
		fail(w, 500, "读取账号失败")
		return
	}
	respond(w, 200, map[string]any{"id": p.PlatformAdminID, "email": email, "displayName": name, "avatarUrl": avatarURL, "role": role})
}

// platformLogout 吊销当前平台超管会话令牌。
func (a *API) platformLogout(w http.ResponseWriter, r *http.Request, p auth.Principal) {
	if _, err := a.db.Exec(r.Context(), `update platform_session set revoked_at=now() where id=$1 and admin_id=$2`, p.SessionID, p.PlatformAdminID); err != nil {
		fail(w, 500, "退出失败")
		return
	}
	respond(w, 200, map[string]any{"status": "OK"})
}

// platformPassword 已停用平台超管密码修改，统一返回 410。
func (a *API) platformPassword(w http.ResponseWriter, r *http.Request) {
	failCode(w, http.StatusGone, "SSO_ONLY", "平台运营台已收口为 Google 授权登录，已停用密码修改")
}
