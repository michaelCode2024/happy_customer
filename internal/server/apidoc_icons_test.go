package server

import (
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
)

// 每个文档入口使用独立插图。章节顺序变化时，目录和对应小节仍按同一语义选图。
func TestDocIconCoverage(t *testing.T) {
	seen := map[string]bool{}
	for _, d := range docSet {
		box := docPageBoxes[d.Slug]
		if box == "" || seen[box] {
			t.Errorf("missing or duplicate icon for %s", d.Slug)
		}
		seen[box] = true
	}
	page := renderDocPage("# 测试\n## 坐席接口\n## 消息接口\n", docSet[0])
	for _, key := range []string{"agent", "message"} {
		box := docSectionBoxes[key]
		if box == "" || !strings.Contains(string(page.Nav), box) || !strings.Contains(string(page.Body), box) {
			t.Errorf("icon mismatch for %s", key)
		}
	}
}

// 独立预览从内嵌资源读取图集，受限部署沿用文档路由的访问控制。
func TestDocIconAssets(t *testing.T) {
	public := OpenAPIDocsHandler()
	private := http.NewServeMux()
	registerDocsRoutes(private, func(http.HandlerFunc) http.HandlerFunc {
		return func(w http.ResponseWriter, r *http.Request) { w.WriteHeader(http.StatusForbidden) }
	})
	for _, path := range []string{"/docs/icons-pages.png", "/docs/icons-sections.png"} {
		rec := httptest.NewRecorder()
		public.ServeHTTP(rec, httptest.NewRequest(http.MethodGet, path, nil))
		if rec.Code != http.StatusOK || rec.Header().Get("Content-Type") != "image/png" || rec.Body.Len() == 0 {
			t.Errorf("missing PNG for %s: %d", path, rec.Code)
		}
		rec = httptest.NewRecorder()
		private.ServeHTTP(rec, httptest.NewRequest(http.MethodGet, path, nil))
		if rec.Code != http.StatusForbidden {
			t.Errorf("expected protected icon %s, got %d", path, rec.Code)
		}
	}
}
