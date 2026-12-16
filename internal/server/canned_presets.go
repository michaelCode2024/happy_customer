package server

import (
	_ "embed"
	"encoding/json"
	"net/http"
	"strings"

	"github.com/google/uuid"

	"github.com/tongyu/tongyu/internal/ai"
	"github.com/tongyu/tongyu/internal/auth"
)

//go:embed canned_presets.json
var rawCannedPresetsJSON []byte

// CannedPresetItem 表示单条预置的商务快捷回复模板。
type CannedPresetItem struct {
	Key     string `json:"key"`
	Title   string `json:"title"`
	Content string `json:"content"`
}

type cannedPresetsDoc struct {
	Presets map[string][]CannedPresetItem `json:"presets"`
}

// loadEmbeddedCannedPresets 解析内嵌的 6 语种商务快捷回复预置库，解析异常时返回空映射。
func loadEmbeddedCannedPresets() map[string][]CannedPresetItem {
	var doc cannedPresetsDoc
	if err := json.Unmarshal(rawCannedPresetsJSON, &doc); err != nil || doc.Presets == nil {
		return map[string][]CannedPresetItem{}
	}
	return doc.Presets
}

// consoleCannedResponsePresets 返回系统内置的 6 语种（英/简中/西/日/韩/葡）地道商务快捷回复预置模板列表。
func (a *API) consoleCannedResponsePresets(w http.ResponseWriter, r *http.Request, _ auth.Principal) {
	presets := loadEmbeddedCannedPresets()
	lang := strings.ToLower(strings.TrimSpace(r.URL.Query().Get("lang")))
	if lang != "" {
		items := presets[lang]
		if items == nil {
			items = []CannedPresetItem{}
		}
		respond(w, 200, map[string]any{"lang": lang, "items": items})
		return
	}
	respond(w, 200, map[string]any{"presets": presets})
}

// consoleImportCannedResponsePresets 按指定语种（默认 en）为当前租户幂等导入内置商务快捷回复，按标题去重跳过已有项。
func (a *API) consoleImportCannedResponsePresets(w http.ResponseWriter, r *http.Request, p auth.Principal) {
	var in struct {
		Lang    string `json:"lang"`
		InboxID string `json:"inboxId"`
	}
	if !decode(w, r, &in) {
		return
	}
	lang := strings.ToLower(strings.TrimSpace(in.Lang))
	if lang == "" {
		lang = "en"
	}
	presets := loadEmbeddedCannedPresets()
	templates := presets[lang]
	if len(templates) == 0 {
		fail(w, 400, "不支持的快捷回复预置语种")
		return
	}

	var inboxID *uuid.UUID
	if strings.TrimSpace(in.InboxID) != "" {
		parsed, err := uuid.Parse(strings.TrimSpace(in.InboxID))
		if err != nil {
			fail(w, 400, "inboxId 不合法")
			return
		}
		var own bool
		if err := a.db.QueryRow(r.Context(), `select exists(select 1 from inbox where id=$1 and tenant_id=$2)`, parsed, p.TenantID).Scan(&own); err != nil || !own {
			fail(w, 400, "入口不存在或不属于当前企业")
			return
		}
		inboxID = &parsed
	}

	rows, err := a.db.Query(r.Context(), `select lower(trim(title)) from canned_response where tenant_id = $1`, p.TenantID)
	if err != nil {
		fail(w, 500, "读取现有快捷回复失败")
		return
	}
	existingTitles := make(map[string]struct{}, 16)
	for rows.Next() {
		var t string
		if err := rows.Scan(&t); err == nil && t != "" {
			existingTitles[t] = struct{}{}
		}
	}
	rows.Close()

	imported := 0
	skipped := 0
	for _, tpl := range templates {
		cleanTitle := ai.SanitizeText(strings.TrimSpace(tpl.Title))
		cleanContent := ai.SanitizeText(strings.TrimSpace(tpl.Content))
		if cleanTitle == "" || cleanContent == "" {
			continue
		}
		normKey := strings.ToLower(cleanTitle)
		if _, dup := existingTitles[normKey]; dup {
			skipped++
			continue
		}
		if _, err := a.db.Exec(r.Context(),
			`insert into canned_response(id, tenant_id, inbox_id, title, content) values($1,$2,$3,$4,$5)`,
			uuid.New(), p.TenantID, inboxID, cleanTitle, cleanContent,
		); err != nil {
			fail(w, 500, "导入快捷回复模板失败")
			return
		}
		existingTitles[normKey] = struct{}{}
		imported++
	}
	if imported > 0 {
		a.assetsChanged(r, p)
	}
	respond(w, 200, map[string]any{
		"lang":     lang,
		"imported": imported,
		"skipped":  skipped,
	})
}
