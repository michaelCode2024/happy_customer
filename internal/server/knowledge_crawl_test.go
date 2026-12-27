package server

import (
	"context"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
)

func TestKnowledgeCrawlRejectsSSRFTargets(t *testing.T) {
	crawler := newProductionKnowledgeCrawler()
	blocked := []string{
		"http://127.0.0.1:8080/admin",
		"http://localhost/secret",
		"http://10.0.0.1/internal",
		"http://169.254.169.254/latest/meta-data/",
		"file:///etc/passwd",
		"javascript:alert(1)",
	}
	for _, target := range blocked {
		_, status, _ := crawler.crawlPreview(context.Background(), CrawlPreviewRequest{
			URL:      target,
			MaxPages: 1,
		})
		if status != http.StatusBadRequest {
			t.Errorf("target %q: got status %d, want 400", target, status)
		}
	}
}

func TestKnowledgeCrawlExtractsStructuredDraftsAndSubpages(t *testing.T) {
	mux := http.NewServeMux()
	mux.HandleFunc("/", func(w http.ResponseWriter, r *http.Request) {
		w.Header().Set("Content-Type", "text/html; charset=utf-8")
		_, _ = w.Write([]byte(`<!doctype html>
<html>
<head>
  <title>Acme Support Center</title>
  <style>.hidden{display:none}</style>
  <script>console.log("secret script noise")</script>
</head>
<body>
  <nav><a href="/faq">FAQ</a><a href="https://external.example.com/faq">External</a></nav>
  <main>
    <h1>Welcome to Acme</h1>
    <p>Acme provides reliable cloud billing and instant invoicing for teams worldwide.</p>
    <h2>How do I reset my password?</h2>
    <p>Click Forgot Password on the login screen and follow the emailed verification link.</p>
  </main>
  <footer>Copyright Acme Corp</footer>
</body>
</html>`))
	})
	mux.HandleFunc("/faq", func(w http.ResponseWriter, r *http.Request) {
		w.Header().Set("Content-Type", "text/html; charset=utf-8")
		_, _ = w.Write([]byte(`<!doctype html>
<html>
<head><title>Frequently Asked Questions</title></head>
<body>
  <dl>
    <dt>What is your refund policy?</dt>
    <dd>All annual subscriptions include a full 14-day no-questions-asked refund guarantee.</dd>
  </dl>
</body>
</html>`))
	})

	ts := httptest.NewServer(mux)
	defer ts.Close()

	// Use test server client with validation stubbed only for this local httptest fixture.
	crawler := &knowledgeCrawler{
		client:      ts.Client(),
		validateURL: func(ctx context.Context, rawURL string) error { return nil },
	}
	res, status, msg := crawler.crawlPreview(context.Background(), CrawlPreviewRequest{
		URL:      ts.URL + "/",
		MaxPages: 2,
	})
	if status != 0 {
		t.Fatalf("crawlPreview failed: status=%d msg=%s", status, msg)
	}
	if len(res.PagesCrawled) != 2 {
		t.Fatalf("expected 2 crawled pages, got %v", res.PagesCrawled)
	}
	if res.TotalEntries < 3 {
		t.Fatalf("expected at least 3 extracted entries, got %d: %+v", res.TotalEntries, res.Entries)
	}

	var foundPassword, foundRefund bool
	for _, entry := range res.Entries {
		if strings.Contains(entry.Content, "secret script noise") || strings.Contains(entry.Content, "Copyright Acme Corp") {
			t.Fatalf("noise leaked into entry content: %+v", entry)
		}
		if strings.Contains(entry.Title, "reset my password") {
			foundPassword = true
			if entry.QuestionExamples == "" || entry.SourceURL == "" {
				t.Fatalf("expected questionExamples and sourceUrl on entry: %+v", entry)
			}
		}
		if strings.Contains(entry.Title, "refund policy") {
			foundRefund = true
		}
	}
	if !foundPassword || !foundRefund {
		t.Fatalf("missing expected sections: foundPassword=%v foundRefund=%v entries=%+v", foundPassword, foundRefund, res.Entries)
	}
}
