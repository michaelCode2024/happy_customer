package server

import (
	"bytes"
	"encoding/base64"
	"encoding/xml"
	"fmt"
	"net/http"
	"os"
	"path/filepath"
	"strings"
)

// fallbackWebClipPNG is a valid minimal 1x1 purple-indigo PNG image used only
// when no brand icon PNG exists on disk (such as in isolated unit tests).
var fallbackWebClipPNG = []byte{
	0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a,
	0x00, 0x00, 0x00, 0x0d, 0x49, 0x48, 0x44, 0x52,
	0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
	0x08, 0x02, 0x00, 0x00, 0x00, 0x90, 0x77, 0x53,
	0xde, 0x00, 0x00, 0x00, 0x0c, 0x49, 0x44, 0x41,
	0x54, 0x08, 0xd7, 0x63, 0x98, 0xa9, 0xfb, 0x0f,
	0x00, 0x03, 0x04, 0x01, 0x82, 0x8e, 0xc3, 0x1f,
	0xc5, 0x00, 0x00, 0x00, 0x00, 0x49, 0x45, 0x4e,
	0x44, 0xae, 0x42, 0x60, 0x82,
}

// registerMobileConfig mounts the dynamic Apple iOS WebClip configuration
// profile endpoint regardless of whether StaticDir is configured.
func (a *API) registerMobileConfig(mux *http.ServeMux) {
	mux.HandleFunc("GET /downloads/keenchat.mobileconfig", a.serveKeenChatMobileConfig)
}

// serveKeenChatMobileConfig generates and serves an Apple Configuration Profile
// (.mobileconfig) that installs KeenChat Agent Console as a full-screen iOS Home
// Screen WebClip with the embedded brand icon.
func (a *API) serveKeenChatMobileConfig(w http.ResponseWriter, r *http.Request) {
	origin := a.resolveMobileConfigOrigin(r)
	iconBytes := a.loadMobileConfigIcon()
	payload := buildKeenChatMobileConfig(origin, iconBytes)

	w.Header().Set("Content-Type", "application/x-apple-aspen-config")
	w.Header().Set("Content-Disposition", `attachment; filename="KeenChat.mobileconfig"`)
	w.Header().Set("Cache-Control", "no-cache")
	w.WriteHeader(http.StatusOK)
	_, _ = w.Write(payload)
}

// resolveMobileConfigOrigin determines the public origin embedded into the
// WebClip URL, preferring configured PublicBaseURL and falling back to request headers.
func (a *API) resolveMobileConfigOrigin(r *http.Request) string {
	if base := strings.TrimRight(strings.TrimSpace(a.cfg.PublicBaseURL), "/"); base != "" {
		return base
	}
	if r != nil && strings.TrimSpace(r.Host) != "" {
		scheme := "https"
		if proto := strings.ToLower(strings.TrimSpace(r.Header.Get("X-Forwarded-Proto"))); proto == "http" || proto == "https" {
			scheme = proto
		} else if r.TLS == nil && (strings.HasPrefix(r.Host, "127.0.0.1") || strings.HasPrefix(r.Host, "localhost")) {
			scheme = "http"
		}
		return scheme + "://" + strings.TrimSpace(r.Host)
	}
	return "https://chat.kitspry.com"
}

// loadMobileConfigIcon loads the KeenChat PNG brand icon from known static or
// repository asset paths, falling back to fallbackWebClipPNG if none exist.
func (a *API) loadMobileConfigIcon() []byte {
	candidates := make([]string, 0, 6)
	if a.cfg.StaticDir != "" {
		candidates = append(candidates,
			filepath.Join(a.cfg.StaticDir, "website", "apple-touch-icon.png"),
			filepath.Join(a.cfg.StaticDir, "website", "favicon-64.png"),
			filepath.Join(a.cfg.StaticDir, "console", "icons", "apple-touch-icon.png"),
			filepath.Join(a.cfg.StaticDir, "console", "favicon.png"),
		)
	}
	candidates = append(candidates,
		filepath.Join("apps", "website", "apple-touch-icon.png"),
		filepath.Join("apps", "website", "favicon-64.png"),
	)
	pngMagic := []byte{0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a}
	for _, path := range candidates {
		data, err := os.ReadFile(path)
		if err == nil && len(data) > len(pngMagic) && bytes.HasPrefix(data, pngMagic) {
			return data
		}
	}
	return fallbackWebClipPNG
}

// buildKeenChatMobileConfig renders a valid Apple plist XML WebClip profile
// targeting <origin>/console/?surface=agent&from=ios_app with base64 PNG icon data.
func buildKeenChatMobileConfig(origin string, iconPNG []byte) []byte {
	if len(iconPNG) == 0 {
		iconPNG = fallbackWebClipPNG
	}
	targetURL := strings.TrimRight(origin, "/") + "/console/?surface=agent&from=ios_app"
	var escapedURL bytes.Buffer
	_ = xml.EscapeText(&escapedURL, []byte(targetURL))
	iconBase64 := base64.StdEncoding.EncodeToString(iconPNG)

	xmlDoc := fmt.Sprintf(`<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>PayloadContent</key>
	<array>
		<dict>
			<key>FullScreen</key>
			<true/>
			<key>Icon</key>
			<data>%s</data>
			<key>IgnoreManifestScope</key>
			<true/>
			<key>IsRemovable</key>
			<true/>
			<key>Label</key>
			<string>KeenChat</string>
			<key>PayloadDescription</key>
			<string>KeenChat AI 客服工作台桌面快捷方式</string>
			<key>PayloadDisplayName</key>
			<string>KeenChat</string>
			<key>PayloadIdentifier</key>
			<string>com.kitspry.keenchat.webclip</string>
			<key>PayloadType</key>
			<string>com.apple.webClip.managed</string>
			<key>PayloadUUID</key>
			<string>8C4A7F20-9B12-4E81-A31D-7F5C0B2D9E11</string>
			<key>PayloadVersion</key>
			<integer>1</integer>
			<key>Precomposed</key>
			<true/>
			<key>URL</key>
			<string>%s</string>
		</dict>
	</array>
	<key>PayloadDescription</key>
	<string>在 iPhone 主屏幕一键安装 KeenChat 客服工作台</string>
	<key>PayloadDisplayName</key>
	<string>KeenChat</string>
	<key>PayloadIdentifier</key>
	<string>com.kitspry.keenchat.profile</string>
	<key>PayloadOrganization</key>
	<string>KitSpry</string>
	<key>PayloadRemovalDisallowed</key>
	<false/>
	<key>PayloadType</key>
	<string>Configuration</string>
	<key>PayloadUUID</key>
	<string>4E9B2D10-6F38-4C72-9A5E-1D8C3B7A4F22</string>
	<key>PayloadVersion</key>
	<integer>1</integer>
</dict>
</plist>
`, iconBase64, escapedURL.String())
	return []byte(xmlDoc)
}
