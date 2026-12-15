package server

import (
	"context"
	"net/http"
	"regexp"
	"strings"
	"sync"
	"time"

	"github.com/google/uuid"
	"github.com/tongyu/tongyu/internal/auth"
	"github.com/tongyu/tongyu/internal/telegram"
)

var (
	platformAdminSchemaOnce sync.Once
	platformTestAccountRe   = regexp.MustCompile(`(?i)(test|demo|probe|pentest|sandbox|dummy|fake|example\.com|localhost|@test\.)`)
	platformAccountIdentRe  = regexp.MustCompile(`^[a-z0-9._@+\-]{3,160}$`)
)

// ensurePlatformAdminSchema 幂等扩展 platform_admin 表结构，支持 PENDING/ACTIVE/DISABLED 状态与审批元数据。
func (a *API) ensurePlatformAdminSchema(ctx context.Context) {
	if a == nil || a.db == nil {
		return
	}
	a.ensureSSOAvatarSchema(ctx)
	platformAdminSchemaOnce.Do(func() {
		_, _ = a.db.Exec(ctx, `alter table platform_admin drop constraint if exists platform_admin_status_check`)
		_, _ = a.db.Exec(ctx, `alter table platform_admin add constraint platform_admin_status_check check (status in ('PENDING','ACTIVE','DISABLED'))`)
		_, _ = a.db.Exec(ctx, `alter table platform_admin add column if not exists avatar_url text not null default ''`)
		_, _ = a.db.Exec(ctx, `alter table platform_admin add column if not exists apply_note text not null default ''`)
		_, _ = a.db.Exec(ctx, `alter table platform_admin add column if not exists source varchar(32) not null default 'seed'`)
		_, _ = a.db.Exec(ctx, `alter table platform_admin add column if not exists approved_by varchar(200) not null default ''`)
		_, _ = a.db.Exec(ctx, `alter table platform_admin add column if not exists approved_at timestamptz`)
		_, _ = a.db.Exec(ctx, `alter table platform_admin add column if not exists last_login_at timestamptz`)
		_, _ = a.db.Exec(ctx, `alter table platform_admin add column if not exists has_custom_password boolean not null default true`)
		_, _ = a.db.Exec(ctx, `create index if not exists platform_admin_status_idx on platform_admin(status, created_at desc)`)
	})
}

// isPlatformTestAccount 判断注册申请字段是否属于自动化测试或压测流量，用于静默免推私密运营通知。
func isPlatformTestAccount(email, displayName, note string) bool {
	joined := strings.TrimSpace(email + " " + displayName + " " + note)
	return platformTestAccountRe.MatchString(joined)
}

// localizePlatformAuditAction 将平台审计动作标识映射为可读的中文操作类型文案。
func localizePlatformAuditAction(action string) string {
	switch strings.TrimSpace(action) {
	case "platform.sso_login":
		return "Google 单点登录"
	case "platform.password_login":
		return "账号密码登录"
	case "platform.password_update":
		return "更新登录密码"
	case "platform.admin_create":
		return "新建管理员账号"
	case "platform.admin_approve":
		return "审批通过账号"
	case "platform.admin_reject":
		return "驳回注册申请"
	case "platform.admin_enable":
		return "启用管理员账号"
	case "platform.admin_disable":
		return "停用管理员账号"
	case "platform.admin_reset_password":
		return "重置管理员密码"
	case "platform.logout":
		return "退出登录"
	default:
		if strings.HasPrefix(action, "platform.") {
			return "平台管理操作"
		}
		return "系统操作"
	}
}

// canPlatformPasswordLogin 判断平台管理员记录是否允许使用账号密码方式登录。
// 当密码哈希为空、未开启独立密码、或命中 ADMIN_ALLOWED_EMAILS 白名单但来源为 SSO/公开注册而非显式非 SSO 独立密码时拒绝登录。
func canPlatformPasswordLogin(email, pwdHash, source string, hasCustomPassword bool) bool {
	if strings.TrimSpace(pwdHash) == "" || !hasCustomPassword {
		return false
	}
	if isAdminAllowedEmail(email) {
		src := strings.ToLower(strings.TrimSpace(source))
		if src == "" || src == "sso_whitelist" || src == "sso" || src == "register" {
			return false
		}
	}
	return true
}

// platformLogin 处理平台管理员账号或邮箱密码登录，拦截待审批与已停用账号并签发 8 小时会话令牌。
func (a *API) platformLogin(w http.ResponseWriter, r *http.Request) {
	a.ensurePlatformAdminSchema(r.Context())
	var in struct {
		Email    string `json:"email"`
		Username string `json:"username"`
		Password string `json:"password"`
	}
	if !decode(w, r, &in) {
		return
	}
	ident := strings.ToLower(strings.TrimSpace(in.Email))
	if ident == "" {
		ident = strings.ToLower(strings.TrimSpace(in.Username))
	}
	if ident == "" || in.Password == "" {
		failCode(w, http.StatusBadRequest, "INVALID_CREDENTIALS", "请输入账号或邮箱及登录密码")
		return
	}

	var id uuid.UUID
	var email, name, avatarURL, role, status, pwdHash, source string
	var hasCustomPassword bool
	err := a.db.QueryRow(r.Context(), `
		select id, email, display_name, coalesce(avatar_url,''), role, status, coalesce(password_hash,''), coalesce(source,'seed'), coalesce(has_custom_password, false)
		from platform_admin
		where lower(email) = $1
		limit 1
	`, ident).Scan(&id, &email, &name, &avatarURL, &role, &status, &pwdHash, &source, &hasCustomPassword)
	if err != nil {
		failCode(w, http.StatusUnauthorized, "INVALID_CREDENTIALS", "账号或密码错误")
		return
	}
	if status == "PENDING" {
		failCode(w, http.StatusForbidden, "PENDING_APPROVAL", "您的注册申请正在等待管理员审批，审批通过后即可登录")
		return
	}
	if status != "ACTIVE" {
		failCode(w, http.StatusForbidden, "ACCOUNT_DISABLED", "当前账号已被停用，请联系管理员")
		return
	}
	if !canPlatformPasswordLogin(email, pwdHash, source, hasCustomPassword) || !auth.VerifyPassword(pwdHash, in.Password) {
		failCode(w, http.StatusUnauthorized, "INVALID_CREDENTIALS", "账号或密码错误")
		return
	}

	sid := uuid.New()
	token, err := a.tokens.IssuePlatformSession(id, sid, name)
	if err != nil {
		fail(w, http.StatusInternalServerError, "签发登录凭证失败")
		return
	}
	tx, err := a.db.Begin(r.Context())
	if err != nil {
		fail(w, http.StatusInternalServerError, "创建登录会话失败")
		return
	}
	defer tx.Rollback(r.Context()) //nolint:errcheck
	if _, err := tx.Exec(r.Context(), `insert into platform_session(id,admin_id,expires_at) values($1,$2,$3)`, sid, id, time.Now().Add(8*time.Hour)); err != nil {
		fail(w, http.StatusInternalServerError, "创建登录会话失败")
		return
	}
	if _, err := tx.Exec(r.Context(), `update platform_admin set last_login_at = now(), updated_at = now() where id = $1`, id); err != nil {
		fail(w, http.StatusInternalServerError, "更新登录状态失败")
		return
	}
	if err := tx.Commit(r.Context()); err != nil {
		fail(w, http.StatusInternalServerError, "保存登录会话失败")
		return
	}

	a.recordSecurityAudit(r.Context(), nil, "PLATFORM", email, "platform.password_login", "auth", "info", name, extractClientIP(r), r.UserAgent(), "平台管理员使用账号密码登录成功")
	respond(w, http.StatusOK, map[string]any{
		"token":     token,
		"expiresIn": 28800,
		"admin": map[string]any{
			"id":                id,
			"email":             email,
			"displayName":       name,
			"avatarUrl":         avatarURL,
			"role":              role,
			"hasCustomPassword": hasCustomPassword,
		},
	})
}

// platformRegisterApply 接收公开的平台管理员注册申请，写入 PENDING 待审批状态并按需推送私密中文 TG 提醒。
func (a *API) platformRegisterApply(w http.ResponseWriter, r *http.Request) {
	a.ensurePlatformAdminSchema(r.Context())
	var in struct {
		Email       string `json:"email"`
		Username    string `json:"username"`
		DisplayName string `json:"displayName"`
		Password    string `json:"password"`
		ApplyNote   string `json:"applyNote"`
	}
	if !decode(w, r, &in) {
		return
	}
	rawEmail := strings.ToLower(strings.TrimSpace(in.Email))
	rawUsername := strings.ToLower(strings.TrimSpace(in.Username))
	if strings.Contains(rawUsername, "@") {
		failCode(w, http.StatusBadRequest, "INVALID_ACCOUNT", "用户名不允许包含 @ 符号")
		return
	}
	ident := rawEmail
	if ident == "" {
		ident = rawUsername
	}
	if !platformAccountIdentRe.MatchString(ident) {
		failCode(w, http.StatusBadRequest, "INVALID_ACCOUNT", "账号或邮箱格式不正确（需 3~160 位）")
		return
	}
	if isAdminAllowedEmail(rawEmail) || isAdminAllowedEmail(rawUsername) || isAdminAllowedEmail(ident) {
		failCode(w, http.StatusForbidden, "ACCOUNT_RESERVED", "该账号受保护，请使用授权方式登录")
		return
	}
	if len([]rune(in.Password)) < 8 || len([]rune(in.Password)) > 128 {
		failCode(w, http.StatusBadRequest, "WEAK_PASSWORD", "密码长度需在 8~128 位之间")
		return
	}
	displayName := strings.TrimSpace(in.DisplayName)
	if displayName == "" {
		if idx := strings.Index(ident, "@"); idx > 0 {
			displayName = ident[:idx]
		} else {
			displayName = ident
		}
	}
	if len([]rune(displayName)) > 64 {
		displayName = string([]rune(displayName)[:64])
	}
	applyNote := strings.TrimSpace(in.ApplyNote)
	if len([]rune(applyNote)) > 240 {
		applyNote = string([]rune(applyNote)[:240])
	}

	var exists bool
	if err := a.db.QueryRow(r.Context(), `select exists(select 1 from platform_admin where lower(email) = $1)`, ident).Scan(&exists); err != nil {
		fail(w, http.StatusInternalServerError, "校验账号唯一性失败")
		return
	}
	if exists {
		failCode(w, http.StatusConflict, "ACCOUNT_EXISTS", "该账号或邮箱已存在，请直接登录或联系管理员")
		return
	}

	hash, err := auth.HashPassword(in.Password)
	if err != nil {
		failCode(w, http.StatusBadRequest, "WEAK_PASSWORD", err.Error())
		return
	}

	adminID := uuid.New()
	if _, err := a.db.Exec(r.Context(), `
		insert into platform_admin(id, email, display_name, password_hash, role, status, apply_note, source, has_custom_password)
		values($1, $2, $3, $4, 'ADMIN', 'PENDING', $5, 'register', true)
	`, adminID, ident, displayName, hash, applyNote); err != nil {
		fail(w, http.StatusInternalServerError, "提交注册申请失败")
		return
	}

	clientIP := extractClientIP(r)
	a.recordSecurityAudit(r.Context(), nil, "PLATFORM", ident, "platform.register_apply", "auth", "info", displayName, clientIP, r.UserAgent(), "提交平台管理员注册申请（待审批）")

	if a.ops != nil && a.ops.Enabled() && !isPlatformTestAccount(ident, displayName, applyNote) {
		lines := []string{
			"申请账号：" + ident,
			"显示名称：" + displayName,
			"来源 IP：" + clientIP,
		}
		if applyNote != "" {
			lines = append(lines, "申请说明："+applyNote)
		}
		lines = append(lines, "请登录 KeenChat 超管台「账号与审批」页面完成审核。")
		alert := telegram.OpsAlert{
			Title:           "KeenChat 超管台 · 新账号待审批",
			Lines:           lines,
			AlertKey:        "kc_platform_apply:" + ident,
			CooldownSeconds: 300,
		}
		go func() {
			notifyCtx, cancel := context.WithTimeout(context.Background(), 8*time.Second)
			defer cancel()
			_, _ = a.ops.Notify(notifyCtx, alert)
		}()
	}

	respond(w, http.StatusCreated, map[string]any{
		"status":  "PENDING",
		"message": "注册申请已提交，请等待管理员审批通过后登录",
	})
}

// platformMe 返回当前已认证平台管理员的基础资料、角色及待审批申请数量。
func (a *API) platformMe(w http.ResponseWriter, r *http.Request, p auth.Principal) {
	a.ensurePlatformAdminSchema(r.Context())
	var email, name, avatarURL, role, status string
	var hasCustomPassword bool
	if err := a.db.QueryRow(r.Context(), `
		select email, display_name, coalesce(avatar_url,''), role, status, coalesce(has_custom_password, true)
		from platform_admin where id=$1
	`, p.PlatformAdminID).Scan(&email, &name, &avatarURL, &role, &status, &hasCustomPassword); err != nil {
		fail(w, http.StatusInternalServerError, "读取账号失败")
		return
	}
	pendingAdmins := 0
	if role == "SUPER_ADMIN" {
		_ = a.db.QueryRow(r.Context(), `select count(*)::int from platform_admin where status = 'PENDING'`).Scan(&pendingAdmins)
	}
	respond(w, http.StatusOK, map[string]any{
		"id":                p.PlatformAdminID,
		"email":             email,
		"displayName":       name,
		"avatarUrl":         avatarURL,
		"role":              role,
		"status":            status,
		"hasCustomPassword": hasCustomPassword,
		"pendingAdmins":     pendingAdmins,
	})
}

// platformAccountProfile 返回当前登录平台管理员的完整个人中心档案。
func (a *API) platformAccountProfile(w http.ResponseWriter, r *http.Request, p auth.Principal) {
	a.ensurePlatformAdminSchema(r.Context())
	var email, name, avatarURL, role, status, source string
	var hasCustomPassword bool
	var createdAt time.Time
	var lastLoginAt *time.Time
	if err := a.db.QueryRow(r.Context(), `
		select email, display_name, coalesce(avatar_url,''), role, status, coalesce(source,'seed'),
		       coalesce(has_custom_password, true), created_at, last_login_at
		from platform_admin where id=$1
	`, p.PlatformAdminID).Scan(&email, &name, &avatarURL, &role, &status, &source, &hasCustomPassword, &createdAt, &lastLoginAt); err != nil {
		fail(w, http.StatusInternalServerError, "读取个人档案失败")
		return
	}
	respond(w, http.StatusOK, map[string]any{
		"id":                p.PlatformAdminID,
		"email":             email,
		"displayName":       name,
		"avatarUrl":         avatarURL,
		"role":              role,
		"status":            status,
		"source":            source,
		"hasCustomPassword": hasCustomPassword,
		"createdAt":         createdAt,
		"lastLoginAt":       lastLoginAt,
	})
}

// platformAccountMyLogs 返回当前平台管理员最近 10 条中文操作审计日志。
func (a *API) platformAccountMyLogs(w http.ResponseWriter, r *http.Request, p auth.Principal) {
	a.ensurePlatformAdminSchema(r.Context())
	var email string
	if err := a.db.QueryRow(r.Context(), `select email from platform_admin where id=$1`, p.PlatformAdminID).Scan(&email); err != nil {
		fail(w, http.StatusInternalServerError, "读取账号信息失败")
		return
	}
	rows, err := a.db.Query(r.Context(), `
		select id, action, coalesce(detail->>'summary', ''), coalesce(host(ip), coalesce(detail->>'clientIp', '')), created_at
		from audit_log
		where actor_type = 'PLATFORM'
		  and (lower(coalesce(detail->>'actorLabel', '')) = lower($1) or actor_id = $2)
		order by created_at desc
		limit 10
	`, email, p.PlatformAdminID)
	if err != nil {
		fail(w, http.StatusInternalServerError, "读取操作日志失败")
		return
	}
	defer rows.Close()

	items := make([]map[string]any, 0, 10)
	for rows.Next() {
		var id uuid.UUID
		var action, summary, ip string
		var createdAt time.Time
		if rows.Scan(&id, &action, &summary, &ip, &createdAt) == nil {
			items = append(items, map[string]any{
				"id":          id,
				"action":      action,
				"actionLabel": localizePlatformAuditAction(action),
				"summary":     summary,
				"ip":          ip,
				"createdAt":   createdAt,
			})
		}
	}
	respond(w, http.StatusOK, map[string]any{"items": items})
}

// platformLogout 吊销当前平台管理员会话令牌。
func (a *API) platformLogout(w http.ResponseWriter, r *http.Request, p auth.Principal) {
	if _, err := a.db.Exec(r.Context(), `update platform_session set revoked_at=now() where id=$1 and admin_id=$2`, p.SessionID, p.PlatformAdminID); err != nil {
		fail(w, http.StatusInternalServerError, "退出失败")
		return
	}
	respond(w, http.StatusOK, map[string]any{"status": "OK"})
}

// platformPassword 允许已登录平台管理员（含 Google 白名单超管）设置或修改独立登录密码。
func (a *API) platformPassword(w http.ResponseWriter, r *http.Request, p auth.Principal) {
	a.ensurePlatformAdminSchema(r.Context())
	var in struct {
		CurrentPassword string `json:"currentPassword"`
		NewPassword     string `json:"newPassword"`
	}
	if !decode(w, r, &in) {
		return
	}
	if len([]rune(in.NewPassword)) < 8 || len([]rune(in.NewPassword)) > 128 {
		failCode(w, http.StatusBadRequest, "WEAK_PASSWORD", "新密码长度需在 8~128 位之间")
		return
	}

	var email, pwdHash string
	var hasCustomPassword bool
	if err := a.db.QueryRow(r.Context(), `
		select email, password_hash, coalesce(has_custom_password, true)
		from platform_admin where id=$1
	`, p.PlatformAdminID).Scan(&email, &pwdHash, &hasCustomPassword); err != nil {
		fail(w, http.StatusInternalServerError, "读取账号失败")
		return
	}
	if hasCustomPassword {
		if in.CurrentPassword == "" || !auth.VerifyPassword(pwdHash, in.CurrentPassword) {
			failCode(w, http.StatusBadRequest, "INVALID_PASSWORD", "当前原密码不正确")
			return
		}
	}

	newHash, err := auth.HashPassword(in.NewPassword)
	if err != nil {
		failCode(w, http.StatusBadRequest, "WEAK_PASSWORD", err.Error())
		return
	}
	if _, err := a.db.Exec(r.Context(), `
		update platform_admin
		set password_hash = $2, has_custom_password = true, updated_at = now()
		where id = $1
	`, p.PlatformAdminID, newHash); err != nil {
		fail(w, http.StatusInternalServerError, "更新密码失败")
		return
	}
	// 修改密码后吊销该管理员除当前会话外的全部其他活跃会话。
	if _, err := a.db.Exec(r.Context(), `
		update platform_session
		set revoked_at = now()
		where admin_id = $1 and id <> $2 and revoked_at is null
	`, p.PlatformAdminID, p.SessionID); err != nil && a.logger != nil {
		a.logger.Warn("revoke other platform sessions after password update failed", "adminId", p.PlatformAdminID, "error", err)
	}

	summary := "在个人中心修改登录密码"
	if !hasCustomPassword {
		summary = "在个人中心首次设置独立登录密码"
	}
	a.recordSecurityAudit(r.Context(), nil, "PLATFORM", email, "platform.password_update", "auth", "info", email, extractClientIP(r), r.UserAgent(), summary)
	respond(w, http.StatusOK, map[string]any{"status": "OK", "message": "登录密码已更新"})
}

// platformAdminsList 返回全量平台管理员账号列表及待审批总数，供超级管理员管理。
func (a *API) platformAdminsList(w http.ResponseWriter, r *http.Request, _ auth.Principal) {
	a.ensurePlatformAdminSchema(r.Context())
	rows, err := a.db.Query(r.Context(), `
		select id, email, display_name, coalesce(avatar_url,''), role, status,
		       coalesce(apply_note,''), coalesce(source,'seed'), coalesce(approved_by,''),
		       approved_at, last_login_at, created_at, coalesce(has_custom_password, true)
		from platform_admin
		order by case status when 'PENDING' then 0 when 'ACTIVE' then 1 else 2 end, created_at desc
	`)
	if err != nil {
		fail(w, http.StatusInternalServerError, "读取平台管理员列表失败")
		return
	}
	defer rows.Close()

	items := make([]map[string]any, 0, 16)
	pendingCount := 0
	for rows.Next() {
		var id uuid.UUID
		var email, name, avatarURL, role, status, applyNote, source, approvedBy string
		var approvedAt, lastLoginAt *time.Time
		var createdAt time.Time
		var hasCustomPassword bool
		if rows.Scan(&id, &email, &name, &avatarURL, &role, &status, &applyNote, &source, &approvedBy, &approvedAt, &lastLoginAt, &createdAt, &hasCustomPassword) == nil {
			if status == "PENDING" {
				pendingCount++
			}
			items = append(items, map[string]any{
				"id":                id,
				"email":             email,
				"displayName":       name,
				"avatarUrl":         avatarURL,
				"role":              role,
				"status":            status,
				"applyNote":         applyNote,
				"source":            source,
				"approvedBy":        approvedBy,
				"approvedAt":        approvedAt,
				"lastLoginAt":       lastLoginAt,
				"createdAt":         createdAt,
				"hasCustomPassword": hasCustomPassword,
			})
		}
	}
	respond(w, http.StatusOK, map[string]any{"items": items, "pendingCount": pendingCount})
}

// platformAdminsCreate 由超级管理员直接创建已激活的平台管理员账号。
func (a *API) platformAdminsCreate(w http.ResponseWriter, r *http.Request, p auth.Principal) {
	a.ensurePlatformAdminSchema(r.Context())
	var in struct {
		Email       string `json:"email"`
		DisplayName string `json:"displayName"`
		Password    string `json:"password"`
		Role        string `json:"role"`
	}
	if !decode(w, r, &in) {
		return
	}
	email := strings.ToLower(strings.TrimSpace(in.Email))
	if !platformAccountIdentRe.MatchString(email) {
		failCode(w, http.StatusBadRequest, "INVALID_ACCOUNT", "账号或邮箱格式不正确")
		return
	}
	if len([]rune(in.Password)) < 8 || len([]rune(in.Password)) > 128 {
		failCode(w, http.StatusBadRequest, "WEAK_PASSWORD", "初始密码长度需在 8~128 位之间")
		return
	}
	role := strings.ToUpper(strings.TrimSpace(in.Role))
	if role != "SUPER_ADMIN" {
		role = "ADMIN"
	}
	displayName := strings.TrimSpace(in.DisplayName)
	if displayName == "" {
		displayName = email
	}

	var exists bool
	if err := a.db.QueryRow(r.Context(), `select exists(select 1 from platform_admin where lower(email)=$1)`, email).Scan(&exists); err != nil {
		fail(w, http.StatusInternalServerError, "校验账号失败")
		return
	}
	if exists {
		failCode(w, http.StatusConflict, "ACCOUNT_EXISTS", "该账号或邮箱已存在")
		return
	}

	hash, err := auth.HashPassword(in.Password)
	if err != nil {
		failCode(w, http.StatusBadRequest, "WEAK_PASSWORD", err.Error())
		return
	}
	var actorEmail string
	_ = a.db.QueryRow(r.Context(), `select email from platform_admin where id=$1`, p.PlatformAdminID).Scan(&actorEmail)

	newID := uuid.New()
	if _, err := a.db.Exec(r.Context(), `
		insert into platform_admin(id, email, display_name, password_hash, role, status, apply_note, source, approved_by, approved_at, has_custom_password)
		values($1, $2, $3, $4, $5, 'ACTIVE', '超级管理员直接创建', 'admin_created', $6, now(), true)
	`, newID, email, displayName, hash, role, actorEmail); err != nil {
		fail(w, http.StatusInternalServerError, "创建管理员账号失败")
		return
	}
	a.recordSecurityAudit(r.Context(), nil, "PLATFORM", actorEmail, "platform.admin_create", "admin", "info", email, extractClientIP(r), r.UserAgent(), "创建平台管理员账号 "+email)
	respond(w, http.StatusCreated, map[string]any{"id": newID, "email": email, "displayName": displayName, "role": role, "status": "ACTIVE"})
}

// platformAdminsReview 审批待审核的平台管理员注册申请（通过激活或驳回停用）。
func (a *API) platformAdminsReview(w http.ResponseWriter, r *http.Request, p auth.Principal) {
	a.ensurePlatformAdminSchema(r.Context())
	var in struct {
		ID       string `json:"id"`
		Decision string `json:"decision"`
		Role     string `json:"role"`
	}
	if !decode(w, r, &in) {
		return
	}
	targetID, err := uuid.Parse(strings.TrimSpace(in.ID))
	if err != nil {
		failCode(w, http.StatusBadRequest, "INVALID_ID", "无效的账号编号")
		return
	}
	decision := strings.ToLower(strings.TrimSpace(in.Decision))
	if decision != "approve" && decision != "reject" {
		failCode(w, http.StatusBadRequest, "INVALID_DECISION", "审批结论仅支持 approve 或 reject")
		return
	}
	role := strings.ToUpper(strings.TrimSpace(in.Role))
	if role != "SUPER_ADMIN" {
		role = "ADMIN"
	}
	nextStatus := "ACTIVE"
	if decision == "reject" {
		nextStatus = "DISABLED"
	}

	var actorEmail string
	_ = a.db.QueryRow(r.Context(), `select email from platform_admin where id=$1`, p.PlatformAdminID).Scan(&actorEmail)

	var targetEmail string
	err = a.db.QueryRow(r.Context(), `
		update platform_admin
		set status = $2,
		    role = case when $2 = 'ACTIVE' then $3 else role end,
		    approved_by = $4,
		    approved_at = now(),
		    updated_at = now()
		where id = $1
		returning email
	`, targetID, nextStatus, role, actorEmail).Scan(&targetEmail)
	if err != nil {
		failCode(w, http.StatusNotFound, "NOT_FOUND", "目标管理员账号不存在")
		return
	}
	action := "platform.admin_approve"
	summary := "审批通过注册申请：" + targetEmail
	if decision == "reject" {
		action = "platform.admin_reject"
		summary = "驳回注册申请：" + targetEmail
	}
	a.recordSecurityAudit(r.Context(), nil, "PLATFORM", actorEmail, action, "admin", "info", targetEmail, extractClientIP(r), r.UserAgent(), summary)
	respond(w, http.StatusOK, map[string]any{"status": "OK", "accountStatus": nextStatus})
}

// platformAdminsStatus 启用或停用指定平台管理员账号，停用时同步吊销其活跃会话并禁止停用本人。
func (a *API) platformAdminsStatus(w http.ResponseWriter, r *http.Request, p auth.Principal) {
	a.ensurePlatformAdminSchema(r.Context())
	var in struct {
		ID     string `json:"id"`
		Status string `json:"status"`
	}
	if !decode(w, r, &in) {
		return
	}
	targetID, err := uuid.Parse(strings.TrimSpace(in.ID))
	if err != nil {
		failCode(w, http.StatusBadRequest, "INVALID_ID", "无效的账号编号")
		return
	}
	nextStatus := strings.ToUpper(strings.TrimSpace(in.Status))
	if nextStatus != "ACTIVE" && nextStatus != "DISABLED" {
		failCode(w, http.StatusBadRequest, "INVALID_STATUS", "状态仅支持 ACTIVE 或 DISABLED")
		return
	}
	if nextStatus == "DISABLED" && targetID == p.PlatformAdminID {
		failCode(w, http.StatusBadRequest, "SELF_DISABLE", "无法停用当前正在使用的账号")
		return
	}

	var targetEmail string
	if err := a.db.QueryRow(r.Context(), `
		update platform_admin set status = $2, updated_at = now() where id = $1 returning email
	`, targetID, nextStatus).Scan(&targetEmail); err != nil {
		failCode(w, http.StatusNotFound, "NOT_FOUND", "目标管理员账号不存在")
		return
	}
	if nextStatus == "DISABLED" {
		_, _ = a.db.Exec(r.Context(), `update platform_session set revoked_at = now() where admin_id = $1 and revoked_at is null`, targetID)
	}
	var actorEmail string
	_ = a.db.QueryRow(r.Context(), `select email from platform_admin where id=$1`, p.PlatformAdminID).Scan(&actorEmail)
	action := "platform.admin_enable"
	summary := "启用平台管理员账号：" + targetEmail
	if nextStatus == "DISABLED" {
		action = "platform.admin_disable"
		summary = "停用平台管理员账号：" + targetEmail
	}
	a.recordSecurityAudit(r.Context(), nil, "PLATFORM", actorEmail, action, "admin", "info", targetEmail, extractClientIP(r), r.UserAgent(), summary)
	respond(w, http.StatusOK, map[string]any{"status": "OK", "accountStatus": nextStatus})
}

// platformAdminsResetPassword 由超级管理员重置指定平台管理员的登录密码并吊销旧会话。
func (a *API) platformAdminsResetPassword(w http.ResponseWriter, r *http.Request, p auth.Principal) {
	a.ensurePlatformAdminSchema(r.Context())
	var in struct {
		ID          string `json:"id"`
		NewPassword string `json:"newPassword"`
	}
	if !decode(w, r, &in) {
		return
	}
	targetID, err := uuid.Parse(strings.TrimSpace(in.ID))
	if err != nil {
		failCode(w, http.StatusBadRequest, "INVALID_ID", "无效的账号编号")
		return
	}
	if len([]rune(in.NewPassword)) < 8 || len([]rune(in.NewPassword)) > 128 {
		failCode(w, http.StatusBadRequest, "WEAK_PASSWORD", "新密码长度需在 8~128 位之间")
		return
	}
	hash, err := auth.HashPassword(in.NewPassword)
	if err != nil {
		failCode(w, http.StatusBadRequest, "WEAK_PASSWORD", err.Error())
		return
	}

	var targetEmail string
	if err := a.db.QueryRow(r.Context(), `
		update platform_admin
		set password_hash = $2, has_custom_password = true, updated_at = now()
		where id = $1
		returning email
	`, targetID, hash).Scan(&targetEmail); err != nil {
		failCode(w, http.StatusNotFound, "NOT_FOUND", "目标管理员账号不存在")
		return
	}
	_, _ = a.db.Exec(r.Context(), `update platform_session set revoked_at = now() where admin_id = $1 and revoked_at is null`, targetID)

	var actorEmail string
	_ = a.db.QueryRow(r.Context(), `select email from platform_admin where id=$1`, p.PlatformAdminID).Scan(&actorEmail)
	a.recordSecurityAudit(r.Context(), nil, "PLATFORM", actorEmail, "platform.admin_reset_password", "admin", "info", targetEmail, extractClientIP(r), r.UserAgent(), "重置平台管理员密码："+targetEmail)
	respond(w, http.StatusOK, map[string]any{"status": "OK", "message": "密码已重置"})
}
