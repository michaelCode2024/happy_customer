package server

import (
	"bytes"
	"encoding/json"
	"os"
	"path/filepath"
	"regexp"
	"strings"
	"testing"
)

// Check both published formats against declared HTTP operations, including
// paths that support several methods. WebSocket routes have a separate guide.
func TestPublicDocCoverage(t *testing.T) {
	var spec struct {
		Paths map[string]map[string]json.RawMessage
	}
	if err := json.Unmarshal(openAPISpec, &spec); err != nil {
		t.Fatal(err)
	}
	operations := map[string]bool{}
	for path, item := range spec.Paths {
		for method := range item {
			if method == "parameters" {
				continue
			}
			operations[strings.ToUpper(method)+" "+path] = true
		}
	}
	rows := regexp.MustCompile("\\| (GET|POST|PUT|PATCH|DELETE) \\| `(/[^`]+)`")
	catalog := map[string]bool{}
	for _, row := range rows.FindAllStringSubmatch(docText["open-api"], -1) {
		path := row[2]
		if strings.HasPrefix(path, "/ws/") {
			continue
		}
		if !strings.HasPrefix(path, "/api/") {
			path = "/api/v1/open" + path
		}
		catalog[row[1]+" "+path] = true
	}
	route := regexp.MustCompile(`HandleFunc\("([A-Z]+ /api/v1/(?:open|widget)/[^"]+)"`)
	files, err := filepath.Glob("*.go")
	if err != nil {
		t.Fatal(err)
	}
	routes := map[string]bool{}
	for _, file := range files {
		if strings.HasSuffix(file, "_test.go") {
			continue
		}
		src, err := os.ReadFile(file)
		if err != nil {
			t.Fatal(err)
		}
		for _, m := range route.FindAllSubmatch(src, -1) {
			routes[string(m[1])] = true
		}
	}
	if len(routes) == 0 {
		t.Fatal("no public routes found")
	}
	for name, entries := range map[string]map[string]bool{"OpenAPI": operations, "Markdown": catalog} {
		for key := range routes {
			if !entries[key] {
				t.Errorf("%s missing %s", name, key)
			}
		}
		for key := range entries {
			if !routes[key] {
				t.Errorf("%s unknown route %s", name, key)
			}
		}
	}
}

func TestEmbeddedAPIDocs(t *testing.T) {
	files := []string{"openapi.json"}
	for _, doc := range docSet {
		files = append(files, doc.File)
	}
	for _, file := range files {
		data, err := os.ReadFile(filepath.Join("..", "..", "docs", file))
		if err != nil {
			t.Fatal(err)
		}
		embedded, err := apidocFS.ReadFile("apidoc/" + file)
		if err != nil {
			t.Fatal(err)
		}
		if !bytes.Equal(bytes.ReplaceAll(data, []byte("\r\n"), []byte("\n")), bytes.ReplaceAll(embedded, []byte("\r\n"), []byte("\n"))) {
			t.Errorf("run scripts/sync-apidoc.sh for %s", file)
		}
	}
}
