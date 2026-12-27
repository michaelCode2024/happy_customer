package server

import (
	"bytes"
	"encoding/base64"
	"encoding/xml"
	"net/http"
	"net/http/httptest"
	"regexp"
	"strings"
	"testing"

	"github.com/tongyu/tongyu/internal/config"
)

func TestKeenChatMobileConfigEndpoint(t *testing.T) {
	api := &API{
		cfg: config.Config{
			PublicBaseURL: "https://chat.kitspry.com",
		},
	}
	mux := http.NewServeMux()
	api.registerMobileConfig(mux)

	req := httptest.NewRequest(http.MethodGet, "/downloads/keenchat.mobileconfig", nil)
	rec := httptest.NewRecorder()
	mux.ServeHTTP(rec, req)

	if rec.Code != http.StatusOK {
		t.Fatalf("status = %d, want 200", rec.Code)
	}
	if ct := rec.Header().Get("Content-Type"); ct != "application/x-apple-aspen-config" {
		t.Fatalf("Content-Type = %q, want application/x-apple-aspen-config", ct)
	}
	if cd := rec.Header().Get("Content-Disposition"); cd != `attachment; filename="KeenChat.mobileconfig"` {
		t.Fatalf("Content-Disposition = %q", cd)
	}

	body := rec.Body.String()
	for _, want := range []string{
		"<key>FullScreen</key>",
		"<key>Precomposed</key>",
		"<string>KeenChat</string>",
		"<string>https://chat.kitspry.com/console/?surface=agent&amp;from=ios_app</string>",
		"<key>Icon</key>",
		"<data>",
	} {
		if !strings.Contains(body, want) {
			t.Fatalf("mobileconfig XML missing %q", want)
		}
	}

	// Verify the XML parses cleanly with encoding/xml.
	dec := xml.NewDecoder(strings.NewReader(body))
	for {
		if _, err := dec.Token(); err != nil {
			if err.Error() == "EOF" {
				break
			}
			t.Fatalf("invalid XML in mobileconfig: %v", err)
		}
	}

	// Verify embedded base64 icon decodes to a valid PNG image.
	reData := regexp.MustCompile(`<data>([A-Za-z0-9+/=\s]+)</data>`)
	m := reData.FindStringSubmatch(body)
	if len(m) < 2 {
		t.Fatal("missing <data> icon payload")
	}
	rawIcon, err := base64.StdEncoding.DecodeString(strings.TrimSpace(m[1]))
	if err != nil {
		t.Fatalf("invalid base64 icon payload: %v", err)
	}
	pngMagic := []byte{0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a}
	if !bytes.HasPrefix(rawIcon, pngMagic) {
		t.Fatalf("decoded icon does not start with PNG magic bytes")
	}
}
