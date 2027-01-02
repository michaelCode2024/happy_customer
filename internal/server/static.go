package server

import (
	"bytes"
	"compress/gzip"
	"crypto/sha256"
	"encoding/hex"
	"encoding/json"
	"html/template"
	"io"
	"io/fs"
	"net/http"
	"os"
	"path/filepath"
	"strconv"
	"strings"
	"sync"
	"time"
)

var h5Page = template.Must(template.New("h5").Parse(`<!doctype html>
<html lang="zh-CN">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1, viewport-fit=cover, interactive-widget=resizes-content">
	<title>KeenChat AI 客服</title>
  <link rel="icon" type="image/png" sizes="64x64" href="/website/favicon-64.png?v=20261226c">
  <link rel="icon" type="image/svg+xml" href="/website/logo.svg?v=20261226c">
  <link rel="shortcut icon" href="/favicon.ico?v=20261226c">
  <style>html,body{margin:0;width:100%;height:100%;overflow:hidden;position:fixed;inset:0;background:#f5f6f8;overscroll-behavior:none}</style>
</head>
<body>
  <script>window.TongYuSettings={{.SettingsJSON}};</script>
  <script src="/widget.js" defer></script>
</body>
</html>`))

// registerStatic serves the same binaries whose URLs are returned by the
// install-snippet and tenant-provisioning APIs. StaticDir is optional for API-
// only deployments, but a configured directory must contain both build outputs.
func (a *API) registerStatic(mux *http.ServeMux) {
	if a.cfg.StaticDir == "" {
		return
	}
	// 官网与控制台各有入口；精确匹配根路径，避免吞掉未知 API 和资源的 404。
	website := filepath.Join(a.cfg.StaticDir, "website")
	// 兼容旧版文档与外链引用的静态 HTML 路径，统一 301 重定向至规范地址以防 404。
	mux.HandleFunc("GET /downloads.html", func(w http.ResponseWriter, r *http.Request) {
		http.Redirect(w, r, "/downloads/", http.StatusMovedPermanently)
	})
	mux.HandleFunc("GET /help.html", func(w http.ResponseWriter, r *http.Request) {
		http.Redirect(w, r, "/docs", http.StatusMovedPermanently)
	})
	mux.HandleFunc("GET /downloads/{$}", func(w http.ResponseWriter, r *http.Request) {
		w.Header().Set("Cache-Control", "no-cache")
		http.ServeFile(w, r, filepath.Join(website, "index.html"))
	})
	// 安装包独立存放，更新客户端无需覆盖网站和业务数据。
	downloadDir := os.Getenv("DOWNLOAD_DIR")
	if downloadDir == "" {
		downloadDir = filepath.Join(a.cfg.StaticDir, "downloads")
	}
	// 描述文件保留苹果识别类型，同时让桌面浏览器明确按文件下载。
	mux.HandleFunc("GET /downloads/tongyu-ios.mobileconfig", func(w http.ResponseWriter, r *http.Request) {
		w.Header().Set("Content-Type", "application/x-apple-aspen-config")
		w.Header().Set("Content-Disposition", `attachment; filename="tongyu-ios.mobileconfig"`)
		w.Header().Set("Cache-Control", "no-cache")
		http.ServeFile(w, r, filepath.Join(downloadDir, "tongyu-ios.mobileconfig"))
	})
	mux.HandleFunc("GET /downloads/release.json", func(w http.ResponseWriter, r *http.Request) {
		a.serveClientReleaseManifest(w, r, downloadDir)
	})
	mux.Handle("GET /downloads/", http.StripPrefix("/downloads/", http.FileServer(http.Dir(downloadDir))))
	mux.HandleFunc("GET /{$}", func(w http.ResponseWriter, r *http.Request) {
		w.Header().Set("Cache-Control", "no-cache")
		http.ServeFile(w, r, filepath.Join(website, "index.html"))
	})
	// 公开 SEO 与 AI 检索端点：显式放行搜索引擎与大模型爬虫，同时严格屏蔽坐席控制台与内部会话路径。
	mux.HandleFunc("GET /robots.txt", func(w http.ResponseWriter, r *http.Request) {
		base := strings.TrimRight(a.cfg.PublicBaseURL, "/")
		if base == "" {
			base = "https://chat.kitspry.com"
		}
		disallow := "Disallow: /console/\nDisallow: /api/\nDisallow: /h5/\nDisallow: /demo/"
		bots := []string{"OAI-SearchBot", "GPTBot", "ChatGPT-User", "ClaudeBot", "PerplexityBot", "Google-Extended", "Bingbot"}
		var sb strings.Builder
		sb.WriteString("User-agent: *\nAllow: /\n")
		sb.WriteString(disallow)
		sb.WriteString("\n\n")
		for _, bot := range bots {
			sb.WriteString("User-agent: ")
			sb.WriteString(bot)
			sb.WriteString("\nAllow: /\n")
			sb.WriteString(disallow)
			sb.WriteString("\n\n")
		}
		sb.WriteString("Sitemap: ")
		sb.WriteString(base)
		sb.WriteString("/sitemap.xml\n")
		w.Header().Set("Content-Type", "text/plain; charset=utf-8")
		w.Header().Set("Cache-Control", "public, max-age=3600")
		_, _ = w.Write([]byte(sb.String()))
	})
	mux.HandleFunc("GET /sitemap.xml", func(w http.ResponseWriter, r *http.Request) {
		base := strings.TrimRight(a.cfg.PublicBaseURL, "/")
		if base == "" {
			base = "https://chat.kitspry.com"
		}
		today := time.Now().Format("2006-01-02")
		urls := []string{
			base + "/",
			base + "/downloads/",
			base + "/docs",
		}
		var sb strings.Builder
		sb.WriteString(`<?xml version="1.0" encoding="UTF-8"?>` + "\n" + `<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">` + "\n")
		for _, u := range urls {
			sb.WriteString("  <url><loc>")
			sb.WriteString(u)
			sb.WriteString("</loc><lastmod>")
			sb.WriteString(today)
			sb.WriteString("</lastmod></url>\n")
		}
		sb.WriteString("</urlset>\n")
		w.Header().Set("Content-Type", "application/xml; charset=utf-8")
		w.Header().Set("Cache-Control", "public, max-age=3600")
		_, _ = w.Write([]byte(sb.String()))
	})
	mux.HandleFunc("GET /llms.txt", func(w http.ResponseWriter, r *http.Request) {
		w.Header().Set("Content-Type", "text/plain; charset=utf-8")
		w.Header().Set("Cache-Control", "public, max-age=3600")
		http.ServeFile(w, r, filepath.Join(website, "llms.txt"))
	})
	mux.HandleFunc("GET /8f4e2a91c7b34d069e51a2c8f7d30b64.txt", func(w http.ResponseWriter, r *http.Request) {
		w.Header().Set("Content-Type", "text/plain; charset=utf-8")
		w.Header().Set("Cache-Control", "public, max-age=86400")
		_, _ = w.Write([]byte("8f4e2a91c7b34d069e51a2c8f7d30b64"))
	})
	mux.Handle("GET /website/", http.StripPrefix("/website/", http.FileServer(http.Dir(website))))
	mux.HandleFunc("GET /favicon.ico", serveRootIcon(
		filepath.Join(website, "favicon.ico"),
		filepath.Join(a.cfg.StaticDir, "console", "favicon.ico"),
	))
	mux.HandleFunc("GET /favicon.png", serveRootIcon(
		filepath.Join(website, "favicon-64.png"),
		filepath.Join(a.cfg.StaticDir, "console", "favicon.png"),
	))
	mux.HandleFunc("GET /favicon.svg", serveRootIcon(
		filepath.Join(website, "logo.svg"),
		filepath.Join(a.cfg.StaticDir, "console", "favicon.svg"),
	))
	mux.HandleFunc("GET /apple-touch-icon.png", serveRootIcon(
		filepath.Join(website, "apple-touch-icon.png"),
		filepath.Join(a.cfg.StaticDir, "console", "icons", "apple-touch-icon.png"),
	))
	mux.HandleFunc("GET /groups.html", func(w http.ResponseWriter, r *http.Request) {
		a.setFrameAncestors(w)
		w.Header().Set("Cache-Control", "no-store")
		http.ServeFile(w, r, filepath.Join(a.cfg.StaticDir, "groups.html"))
	})
	mux.HandleFunc("GET /group-interactions.js", func(w http.ResponseWriter, r *http.Request) {
		w.Header().Set("Cache-Control", "no-store")
		http.ServeFile(w, r, filepath.Join(a.cfg.StaticDir, "group-interactions.js"))
	})
	mux.HandleFunc("GET /group-conference.js", func(w http.ResponseWriter, r *http.Request) {
		w.Header().Set("Cache-Control", "no-store")
		http.ServeFile(w, r, filepath.Join(a.cfg.StaticDir, "group-conference.js"))
	})
	widget := filepath.Join(a.cfg.StaticDir, "widget.js")
	console := filepath.Join(a.cfg.StaticDir, "console")
	mux.HandleFunc("GET /widget.js", func(w http.ResponseWriter, r *http.Request) {
		// 嵌入脚本启用 ETag 304 协商缓存与 Gzip 压缩，缩短访客端首屏加载时间。
		w.Header().Set("Cache-Control", "public, max-age=300, stale-while-revalidate=3600")
		w.Header().Set("Content-Type", "text/javascript; charset=utf-8")
		if strings.Contains(r.Header.Get("Accept-Encoding"), "gzip") {
			item, err := gzipConsoleAsset(widget)
			if err == nil {
				w.Header().Set("ETag", item.etag)
				w.Header().Set("Vary", "Accept-Encoding")
				if r.Header.Get("If-None-Match") == item.etag {
					w.WriteHeader(http.StatusNotModified)
					return
				}
				w.Header().Set("Content-Encoding", "gzip")
				w.Header().Set("Content-Length", strconv.Itoa(len(item.body)))
				_, _ = w.Write(item.body)
				return
			}
		}
		if info, err := os.Stat(widget); err == nil {
			etag := `W/"` + strconv.FormatInt(info.Size(), 16) + `-` + strconv.FormatInt(info.ModTime().Unix(), 16) + `"`
			w.Header().Set("ETag", etag)
			w.Header().Set("Vary", "Accept-Encoding")
			if r.Header.Get("If-None-Match") == etag {
				w.WriteHeader(http.StatusNotModified)
				return
			}
		}
		http.ServeFile(w, r, widget)
	})
	mux.HandleFunc("GET /h5/{inboxKey}", func(w http.ResponseWriter, r *http.Request) {
		key := r.PathValue("inboxKey")
		if key == "" || strings.ContainsAny(key, "/\\") {
			http.NotFound(w, r)
			return
		}
		settings := map[string]any{
			"endpoint":     a.cfg.PublicBaseURL,
			"inboxKey":     key,
			"embedded":     true,
			"source":       "H5",
			"launcher":     "none",
			"autoOpen":     true,
			"parentOrigin": firstNonEmpty(r.URL.Query().Get("parentOrigin"), "*"),
		}
		switch source := r.URL.Query().Get("source"); source {
		case "APP", "PC", "WEB":
			settings["source"] = source
		}
		if theme := r.URL.Query().Get("theme"); theme == "light" || theme == "dark" {
			settings["theme"] = theme
		}
		if color := r.URL.Query().Get("primaryColor"); color != "" {
			settings["primaryColor"] = color
		}
		if title := h5QueryText(r, "title", 40); title != "" {
			settings["title"] = title
		}
		if externalID := r.URL.Query().Get("externalId"); externalID != "" {
			settings["externalId"] = externalID
		}
		if name := h5QueryText(r, "displayName", 80); name != "" {
			settings["displayName"] = name
		}
		if subject := h5QueryText(r, "subject", 80); subject != "" {
			settings["subject"] = subject
		}
		if storage := h5StorageKey(strings.TrimSpace(r.URL.Query().Get("storage"))); storage != "" {
			settings["storage"] = storage
		}
		encoded, err := json.Marshal(settings)
		if err != nil {
			fail(w, 500, "渲染嵌入页失败")
			return
		}
		w.Header().Set("Content-Type", "text/html; charset=utf-8")
		w.Header().Set("Cache-Control", "no-store")
		a.setFrameAncestors(w)
		if err := h5Page.Execute(w, map[string]any{
			"SettingsJSON": template.JS(encoded),
		}); err != nil {
			a.logger.Error("render H5 page failed", "error", err)
		}
	})
	// 旧 HTML 工作台入口已删除；书签与外链统一回到 Flutter /console/。
	redirectLegacyConsoleShell := func(w http.ResponseWriter, r *http.Request) {
		target := "/console/"
		if q := r.URL.RawQuery; q != "" {
			target += "?" + q
		}
		http.Redirect(w, r, target, http.StatusPermanentRedirect)
	}
	mux.HandleFunc("GET /console/desktop.html", redirectLegacyConsoleShell)
	mux.HandleFunc("GET /console/mobile.html", redirectLegacyConsoleShell)
	mux.HandleFunc("GET /console/", func(w http.ResponseWriter, r *http.Request) {
		// Flutter's asset URLs use /console/ as their base. Unknown paths are
		// routed to the index only for browser navigation, not missing assets.
		path := strings.TrimPrefix(r.URL.Path, "/console/")
		if path == "" {
			path = "index.html"
		}
		if !fs.ValidPath(path) || strings.Contains(path, "\\") {
			http.NotFound(w, r)
			return
		}
		file := filepath.Join(console, filepath.FromSlash(path))
		if info, err := os.Stat(file); err != nil || info.IsDir() {
			if strings.Contains(filepath.Base(path), ".") {
				http.NotFound(w, r)
				return
			}
			file = filepath.Join(console, "index.html")
			path = "index.html"
		}
		// 静态资源按类型设置缓存策略，并对可压缩大文件启用内存级 Gzip 缓存与 ETag 304 校验。
		if path == "index.html" {
			w.Header().Set("X-Robots-Tag", "noindex, nofollow")
		}
		w.Header().Set("Cache-Control", consoleCacheControl(path))
		if shouldGzipConsoleAsset(path) && strings.Contains(r.Header.Get("Accept-Encoding"), "gzip") {
			item, err := gzipConsoleAsset(file)
			if err != nil {
				http.Error(w, "读取静态资源失败", http.StatusInternalServerError)
				return
			}
			w.Header().Set("ETag", item.etag)
			w.Header().Set("Vary", "Accept-Encoding")
			if r.Header.Get("If-None-Match") == item.etag {
				w.WriteHeader(http.StatusNotModified)
				return
			}
			if ct := consoleAssetContentType(path); ct != "" {
				w.Header().Set("Content-Type", ct)
			}
			w.Header().Set("Content-Encoding", "gzip")
			w.Header().Set("Content-Length", strconv.Itoa(len(item.body)))
			_, _ = w.Write(item.body)
			return
		}
		http.ServeFile(w, r, file)
	})
	mux.HandleFunc("GET /console", func(w http.ResponseWriter, r *http.Request) {
		http.Redirect(w, r, "/console/", http.StatusPermanentRedirect)
	})
	// 演示页：模拟第三方业务 H5 嵌入客服，不进 /console。
	mux.HandleFunc("GET /demo/{name}", func(w http.ResponseWriter, r *http.Request) {
		name := r.PathValue("name")
		if name == "" || strings.ContainsAny(name, `/\:`) || !strings.HasSuffix(name, ".html") {
			http.NotFound(w, r)
			return
		}
		file := filepath.Join(a.cfg.StaticDir, name)
		if info, err := os.Stat(file); err != nil || info.IsDir() {
			http.NotFound(w, r)
			return
		}
		w.Header().Set("Cache-Control", "no-store")
		w.Header().Set("Content-Type", "text/html; charset=utf-8")
		http.ServeFile(w, r, file)
	})
}

// consoleCacheControl 为控制台静态资源返回分级缓存头。
//
// 引擎与静态中文字体给予 7 天强缓存（配合 stale-while-revalidate）；
// 品牌图标、PWA 图标、MaterialIcons、资源清单与入口 HTML 统一使用 no-cache（配合 ETag 304 校验），
// 确保品牌升级或发版后浏览器与边缘节点立即可见最新图标与清单。
func consoleCacheControl(path string) string {
	lower := strings.ToLower(path)
	switch {
	case strings.Contains(lower, "materialicons"),
		strings.Contains(lower, "assetmanifest"),
		strings.Contains(lower, "fontmanifest"),
		strings.HasPrefix(lower, "assets/assets/brand/"),
		strings.HasPrefix(lower, "icons/"),
		lower == "index.html",
		lower == "flutter_bootstrap.js",
		lower == "flutter_service_worker.js",
		lower == "pwa-release.json",
		lower == "build_stamp.json",
		lower == "version.json":
		return "no-cache"
	case strings.HasPrefix(lower, "canvaskit/"),
		strings.HasPrefix(lower, "assets/"),
		strings.HasSuffix(lower, ".otf"),
		strings.HasSuffix(lower, ".ttf"),
		strings.HasSuffix(lower, ".woff2"):
		return "public, max-age=604800, stale-while-revalidate=2592000"
	case strings.HasSuffix(lower, ".js"),
		strings.HasSuffix(lower, ".css"):
		return "public, max-age=300, must-revalidate"
	default:
		return "no-cache"
	}
}

// shouldGzipConsoleAsset 判断控制台静态文件是否适合启用内存 Gzip 压缩缓存。
//
// 跳过已自带压缩格式的 woff2 与位图图片，覆盖 wasm、js、css、json、svg 与 otf/ttf 字体。
func shouldGzipConsoleAsset(path string) bool {
	lower := strings.ToLower(path)
	return strings.HasSuffix(lower, ".wasm") ||
		strings.HasSuffix(lower, ".js") ||
		strings.HasSuffix(lower, ".css") ||
		strings.HasSuffix(lower, ".json") ||
		strings.HasSuffix(lower, ".svg") ||
		strings.HasSuffix(lower, ".otf") ||
		strings.HasSuffix(lower, ".ttf")
}

// consoleAssetContentType 为常见控制台静态后缀提供明确的 MIME 类型。
func consoleAssetContentType(path string) string {
	lower := strings.ToLower(path)
	switch {
	case strings.HasSuffix(lower, ".wasm"):
		return "application/wasm"
	case strings.HasSuffix(lower, ".js"):
		return "text/javascript; charset=utf-8"
	case strings.HasSuffix(lower, ".css"):
		return "text/css; charset=utf-8"
	case strings.HasSuffix(lower, ".json"):
		return "application/json; charset=utf-8"
	case strings.HasSuffix(lower, ".svg"):
		return "image/svg+xml"
	case strings.HasSuffix(lower, ".otf"):
		return "font/otf"
	case strings.HasSuffix(lower, ".ttf"):
		return "font/ttf"
	default:
		return ""
	}
}

type gzippedFile struct {
	mod  time.Time
	size int64
	etag string
	body []byte
}

var gzipAssetCache sync.Map

// gzipConsoleAsset 读取并按需缓存指定路径的 Gzip 压缩字节与弱 ETag。
//
// 当文件修改时间或原始大小变化时自动失效重建，避免发版后下发陈旧内容。
func gzipConsoleAsset(path string) (gzippedFile, error) {
	info, err := os.Stat(path)
	if err != nil {
		return gzippedFile{}, err
	}
	if cached, ok := gzipAssetCache.Load(path); ok {
		item := cached.(gzippedFile)
		if item.mod.Equal(info.ModTime()) && item.size == info.Size() {
			return item, nil
		}
	}
	raw, err := os.ReadFile(path)
	if err != nil {
		return gzippedFile{}, err
	}
	var buf bytes.Buffer
	zw, err := gzip.NewWriterLevel(&buf, gzip.DefaultCompression)
	if err != nil {
		return gzippedFile{}, err
	}
	if _, err := zw.Write(raw); err != nil {
		_ = zw.Close()
		return gzippedFile{}, err
	}
	if err := zw.Close(); err != nil {
		return gzippedFile{}, err
	}
	item := gzippedFile{
		mod:  info.ModTime(),
		size: info.Size(),
		etag: `W/"` + strconv.FormatInt(info.Size(), 16) + `-` + strconv.FormatInt(info.ModTime().Unix(), 16) + `"`,
		body: buf.Bytes(),
	}
	gzipAssetCache.Store(path, item)
	return item, nil
}

// serveRootIcon 按候选路径顺序返回站点根路径图标，并以 no-cache 防止浏览器长期锁定旧图标。
func serveRootIcon(candidates ...string) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		for _, candidate := range candidates {
			if candidate == "" {
				continue
			}
			info, err := os.Stat(candidate)
			if err != nil || info.IsDir() {
				continue
			}
			w.Header().Set("Cache-Control", "no-cache")
			http.ServeFile(w, r, candidate)
			return
		}
		http.NotFound(w, r)
	}
}

// setFrameAncestors lets the host product iframe /h5 while still allowing an
// allowlist via FRAME_ANCESTORS (space-separated CSP sources).
func (a *API) setFrameAncestors(w http.ResponseWriter) {
	ancestors := a.cfg.FrameAncestors
	if len(ancestors) == 0 {
		ancestors = []string{"*"}
	}
	w.Header().Set("Content-Security-Policy", "frame-ancestors "+strings.Join(ancestors, " "))
}

func h5QueryText(r *http.Request, name string, max int) string {
	value := strings.TrimSpace(r.URL.Query().Get(name))
	runes := []rune(value)
	if max > 0 && len(runes) > max {
		return string(runes[:max])
	}
	return value
}

func h5StorageKey(value string) string {
	if value == "" || len(value) > 64 {
		return ""
	}
	for _, r := range value {
		switch {
		case r >= 'a' && r <= 'z', r >= 'A' && r <= 'Z', r >= '0' && r <= '9', r == '.' || r == '_' || r == '-':
		default:
			return ""
		}
	}
	return value
}

func firstNonEmpty(values ...string) string {
	for _, value := range values {
		if strings.TrimSpace(value) != "" {
			return value
		}
	}
	return ""
}

type cachedArtifactDigest struct {
	modUnixNano int64
	size        int64
	sha256Hex   string
	updatedDate string
}

var releaseDigestCache sync.Map

// computeCachedFileDigest 按文件修改时间与字节大小缓存安装包 SHA-256 摘要，避免高频更新检查重复全盘哈希大体积安装包。
func computeCachedFileDigest(fullPath string) (cachedArtifactDigest, bool) {
	info, err := os.Stat(fullPath)
	if err != nil || info.IsDir() || info.Size() <= 0 {
		return cachedArtifactDigest{}, false
	}
	modNano := info.ModTime().UnixNano()
	size := info.Size()
	if raw, ok := releaseDigestCache.Load(fullPath); ok {
		prev := raw.(cachedArtifactDigest)
		if prev.modUnixNano == modNano && prev.size == size && prev.sha256Hex != "" {
			return prev, true
		}
	}
	f, err := os.Open(fullPath)
	if err != nil {
		return cachedArtifactDigest{}, false
	}
	defer f.Close()
	hasher := sha256.New()
	if _, err := io.Copy(hasher, f); err != nil {
		return cachedArtifactDigest{}, false
	}
	entry := cachedArtifactDigest{
		modUnixNano: modNano,
		size:        size,
		sha256Hex:   hex.EncodeToString(hasher.Sum(nil)),
		updatedDate: info.ModTime().UTC().Format("2006-01-02"),
	}
	releaseDigestCache.Store(fullPath, entry)
	return entry, true
}

// parseDateBuildNumber 将四段日期版本号（如 2027.01.02.2）转换为 10 位整数构建号（如 2027010202）。
func parseDateBuildNumber(version string) int {
	parts := strings.Split(strings.TrimSpace(version), ".")
	if len(parts) < 4 {
		return 0
	}
	y, err1 := strconv.Atoi(parts[0])
	m, err2 := strconv.Atoi(parts[1])
	d, err3 := strconv.Atoi(parts[2])
	s, err4 := strconv.Atoi(parts[3])
	if err1 != nil || err2 != nil || err3 != nil || err4 != nil {
		return 0
	}
	if y < 2024 || m < 1 || m > 12 || d < 1 || d > 31 || s < 0 || s >= 100 {
		return 0
	}
	return y*1000000 + m*10000 + d*100 + s
}

// serveClientReleaseManifest 输出包含 Android、Windows、macOS 与 iOS 真实安装包哈希及构建号的发行清单，
// 供安卓应用内在线升级与桌面客户端新版本检测统一校验。
func (a *API) serveClientReleaseManifest(w http.ResponseWriter, _ *http.Request, downloadDir string) {
	baseManifest := map[string]any{}
	if raw, err := os.ReadFile(filepath.Join(downloadDir, "release.json")); err == nil {
		_ = json.Unmarshal(raw, &baseManifest)
	}

	pwaVersion := ""
	var pwaNotes []string
	pwaPath := filepath.Join(a.cfg.StaticDir, "console", "pwa-release.json")
	if raw, err := os.ReadFile(pwaPath); err == nil {
		var pwa struct {
			Version string   `json:"version"`
			Notes   []string `json:"notes"`
		}
		if json.Unmarshal(raw, &pwa) == nil {
			pwaVersion = strings.TrimSpace(pwa.Version)
			for _, n := range pwa.Notes {
				if trimmed := strings.TrimSpace(n); trimmed != "" {
					pwaNotes = append(pwaNotes, trimmed)
				}
			}
		}
	}

	version := pwaVersion
	if version == "" {
		if v, ok := baseManifest["version"].(string); ok && strings.TrimSpace(v) != "" {
			version = strings.TrimSpace(v)
		} else {
			version = time.Now().UTC().Format("2006.01.02") + ".1"
		}
	}
	buildNumber := parseDateBuildNumber(version)
	if len(pwaNotes) == 0 {
		pwaNotes = []string{"功能体验优化与客户端稳定性提升"}
	}
	updatedAt := time.Now().UTC().Format("2006-01-02")
	if u, ok := baseManifest["updatedAt"].(string); ok && strings.TrimSpace(u) != "" {
		updatedAt = strings.TrimSpace(u)
	}

	buildPlatformEntry := func(filename string) map[string]any {
		digest, ok := computeCachedFileDigest(filepath.Join(downloadDir, filename))
		if !ok {
			return nil
		}
		return map[string]any{
			"version":        version,
			"buildNumber":    buildNumber,
			"url":            "/downloads/" + filename,
			"updatedAt":      digest.updatedDate,
			"sha256":         digest.sha256Hex,
			"bytes":          digest.size,
			"notes":          pwaNotes,
			"force":          false,
			"minBuildNumber": 0,
		}
	}

	platforms := []string{"ios"}
	out := map[string]any{
		"version":     version,
		"buildNumber": buildNumber,
		"updatedAt":   updatedAt,
		"notes":       pwaNotes,
		"ios": map[string]any{
			"version":     version,
			"buildNumber": buildNumber,
			"updatedAt":   updatedAt,
			"notes":       pwaNotes,
			"url":         "/downloads/keenchat.mobileconfig",
		},
	}

	if entry := buildPlatformEntry("keenchat-android.apk"); entry != nil {
		out["android"] = entry
		platforms = append(platforms, "android")
	} else if existing, ok := baseManifest["android"].(map[string]any); ok {
		out["android"] = existing
		platforms = append(platforms, "android")
	}
	if entry := buildPlatformEntry("keenchat-macos.zip"); entry != nil {
		out["macos"] = entry
		platforms = append(platforms, "macos")
	}
	if entry := buildPlatformEntry("keenchat-windows.exe"); entry != nil {
		out["windows"] = entry
		platforms = append(platforms, "windows")
	}
	out["platforms"] = platforms

	w.Header().Set("Content-Type", "application/json; charset=utf-8")
	w.Header().Set("Cache-Control", "no-store")
	_ = json.NewEncoder(w).Encode(out)
}
