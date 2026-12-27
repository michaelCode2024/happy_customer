package server

import (
	"context"
	"errors"
	"fmt"
	"html"
	"io"
	"net"
	"net/http"
	"net/url"
	"regexp"
	"strings"
	"time"
	"unicode/utf8"

	"github.com/tongyu/tongyu/internal/auth"
	"github.com/tongyu/tongyu/internal/webhook"
)

const (
	crawlDefaultMaxPages = 1
	crawlHardMaxPages    = 5
	crawlPageTimeout     = 15 * time.Second
	crawlMaxBodyBytes    = 2 << 20 // 2 MiB
	crawlMaxDraftEntries = 30
)

// CrawlPreviewRequest represents the request payload for POST /api/v1/admin/knowledge/crawl-preview.
type CrawlPreviewRequest struct {
	// URL is the starting web page URL to fetch and parse.
	URL string `json:"url"`
	// MaxPages bounds the total number of same-host pages fetched (default 1, max 5).
	MaxPages int `json:"maxPages"`
}

// CrawlDraftEntry represents a structured knowledge base draft extracted from a
// crawled web page, formatted to feed directly into /api/v1/admin/knowledge/import.
type CrawlDraftEntry struct {
	// Title is the section heading or page title for the knowledge entry.
	Title string `json:"title"`
	// Content is the cleaned plain-text body extracted from the page section.
	Content string `json:"content"`
	// QuestionExamples lists newline-separated sample user queries derived from the heading.
	QuestionExamples string `json:"questionExamples"`
	// SourceURL is the canonical page URL from which the entry was extracted.
	SourceURL string `json:"sourceUrl"`
}

// CrawlPreviewResponse is returned by POST /api/v1/admin/knowledge/crawl-preview.
type CrawlPreviewResponse struct {
	// Entries contains the extracted knowledge base draft items ready for preview and import.
	Entries []CrawlDraftEntry `json:"entries"`
	// PagesCrawled lists the URLs successfully fetched during this preview run.
	PagesCrawled []string `json:"pagesCrawled"`
	// TotalEntries equals len(Entries).
	TotalEntries int `json:"totalEntries"`
}

// knowledgeCrawler encapsulates URL validation and HTTP fetching so tests can
// inject custom transport or validation hooks without disabling production SSRF checks.
type knowledgeCrawler struct {
	client      *http.Client
	validateURL func(ctx context.Context, rawURL string) error
}

// newProductionKnowledgeCrawler constructs a crawler configured with dial-time
// and redirect-time SSRF protection, a 15-second per-request timeout, and public IP validation.
func newProductionKnowledgeCrawler() *knowledgeCrawler {
	dialer := &net.Dialer{
		Timeout:   5 * time.Second,
		KeepAlive: 30 * time.Second,
	}
	transport := &http.Transport{
		Proxy: nil,
		DialContext: func(ctx context.Context, network, addr string) (net.Conn, error) {
			host, port, err := net.SplitHostPort(addr)
			if err != nil {
				return nil, fmt.Errorf("%w: invalid address", webhook.ErrBlockedAddress)
			}
			var ips []net.IP
			if literal := net.ParseIP(host); literal != nil {
				ips = []net.IP{literal}
			} else {
				addrs, lookupErr := net.DefaultResolver.LookupIPAddr(ctx, host)
				if lookupErr != nil || len(addrs) == 0 {
					return nil, fmt.Errorf("%w: host resolution failed", webhook.ErrBlockedAddress)
				}
				for _, a := range addrs {
					if a.IP != nil {
						ips = append(ips, a.IP)
					}
				}
			}
			for _, ip := range ips {
				if webhook.IsDisallowedIP(ip) {
					return nil, fmt.Errorf("%w: %s", webhook.ErrBlockedAddress, ip.String())
				}
			}
			var lastErr error
			for _, ip := range ips {
				conn, dialErr := dialer.DialContext(ctx, network, net.JoinHostPort(ip.String(), port))
				if dialErr == nil {
					return conn, nil
				}
				lastErr = dialErr
			}
			return nil, lastErr
		},
		TLSHandshakeTimeout:   5 * time.Second,
		ResponseHeaderTimeout: crawlPageTimeout,
		ForceAttemptHTTP2:     true,
	}
	client := &http.Client{
		Timeout:   crawlPageTimeout,
		Transport: transport,
		CheckRedirect: func(req *http.Request, via []*http.Request) error {
			if len(via) >= 3 {
				return errors.New("too many redirects")
			}
			return webhook.ValidateEndpointURL(req.Context(), req.URL.String())
		},
	}
	return &knowledgeCrawler{
		client:      client,
		validateURL: webhook.ValidateEndpointURL,
	}
}

// adminKnowledgeCrawlPreview fetches a public web page (and optional same-host
// FAQ/help/pricing subpages) and returns structured knowledge draft entries for
// admin review before import (POST /api/v1/admin/knowledge/crawl-preview).
func (a *API) adminKnowledgeCrawlPreview(w http.ResponseWriter, r *http.Request, p auth.Principal) {
	var in CrawlPreviewRequest
	if !decode(w, r, &in) {
		return
	}
	crawler := newProductionKnowledgeCrawler()
	res, status, msg := crawler.crawlPreview(r.Context(), in)
	if status != 0 {
		fail(w, status, msg)
		return
	}
	respond(w, 200, res)
}

// crawlPreview validates input, fetches up to maxPages same-host pages, and
// returns extracted knowledge drafts or an HTTP status code and error message.
func (c *knowledgeCrawler) crawlPreview(ctx context.Context, in CrawlPreviewRequest) (CrawlPreviewResponse, int, string) {
	rawURL := strings.TrimSpace(in.URL)
	if rawURL == "" {
		return CrawlPreviewResponse{}, 400, "请输入要抓取的网页地址"
	}
	maxPages := in.MaxPages
	if maxPages <= 0 {
		maxPages = crawlDefaultMaxPages
	}
	if maxPages > crawlHardMaxPages {
		maxPages = crawlHardMaxPages
	}
	if err := c.validateURL(ctx, rawURL); err != nil {
		return CrawlPreviewResponse{}, 400, "目标网址不合法或不允许访问内网地址"
	}
	rootParsed, err := url.Parse(rawURL)
	if err != nil || rootParsed.Host == "" {
		return CrawlPreviewResponse{}, 400, "目标网址格式不正确"
	}

	queue := []string{normalizeCrawlURL(rootParsed)}
	visited := map[string]bool{}
	pagesCrawled := make([]string, 0, maxPages)
	entries := make([]CrawlDraftEntry, 0, 12)
	seenTitles := map[string]bool{}

	for len(queue) > 0 && len(pagesCrawled) < maxPages && len(entries) < crawlMaxDraftEntries {
		current := queue[0]
		queue = queue[1:]
		if visited[current] {
			continue
		}
		visited[current] = true

		if err := c.validateURL(ctx, current); err != nil {
			if len(pagesCrawled) == 0 {
				return CrawlPreviewResponse{}, 400, "目标网址不合法或不允许访问内网地址"
			}
			continue
		}

		body, finalURL, fetchErr := c.fetchHTMLPage(ctx, current)
		if fetchErr != nil {
			if len(pagesCrawled) == 0 {
				return CrawlPreviewResponse{}, 422, "抓取网页失败：" + fetchErr.Error()
			}
			continue
		}
		pagesCrawled = append(pagesCrawled, finalURL)

		extracted := extractKnowledgeDraftsFromHTML(body, finalURL)
		for _, item := range extracted {
			key := strings.ToLower(strings.TrimSpace(item.Title))
			if key == "" || seenTitles[key] {
				continue
			}
			seenTitles[key] = true
			entries = append(entries, item)
			if len(entries) >= crawlMaxDraftEntries {
				break
			}
		}

		if len(pagesCrawled) < maxPages {
			baseParsed, parseErr := url.Parse(finalURL)
			if parseErr != nil {
				baseParsed = rootParsed
			}
			candidates := extractCandidateSubpageLinks(body, baseParsed, rootParsed.Hostname())
			for _, link := range candidates {
				if !visited[link] {
					queue = append(queue, link)
				}
			}
		}
	}

	return CrawlPreviewResponse{
		Entries:      entries,
		PagesCrawled: pagesCrawled,
		TotalEntries: len(entries),
	}, 0, ""
}

// fetchHTMLPage downloads a single page with a 15-second timeout and 2 MiB body cap.
func (c *knowledgeCrawler) fetchHTMLPage(ctx context.Context, targetURL string) (string, string, error) {
	reqCtx, cancel := context.WithTimeout(ctx, crawlPageTimeout)
	defer cancel()

	req, err := http.NewRequestWithContext(reqCtx, http.MethodGet, targetURL, nil)
	if err != nil {
		return "", "", errors.New("无法构造请求")
	}
	req.Header.Set("User-Agent", "KeenChat-KnowledgeCrawler/1.0 (+https://chat.kitspry.com)")
	req.Header.Set("Accept", "text/html,application/xhtml+xml,text/plain;q=0.8,*/*;q=0.1")

	resp, err := c.client.Do(req)
	if err != nil {
		return "", "", errors.New("无法连接目标站点或请求超时")
	}
	defer resp.Body.Close()

	if resp.StatusCode < 200 || resp.StatusCode >= 300 {
		return "", "", fmt.Errorf("目标页面返回状态码 %d", resp.StatusCode)
	}
	ct := strings.ToLower(strings.TrimSpace(resp.Header.Get("Content-Type")))
	if ct != "" && !strings.Contains(ct, "text/html") && !strings.Contains(ct, "application/xhtml") && !strings.Contains(ct, "text/plain") {
		return "", "", errors.New("目标地址不是可解析的网页内容")
	}

	raw, err := io.ReadAll(io.LimitReader(resp.Body, crawlMaxBodyBytes))
	if err != nil {
		return "", "", errors.New("读取网页响应失败")
	}
	finalURL := targetURL
	if resp.Request != nil && resp.Request.URL != nil {
		finalURL = normalizeCrawlURL(resp.Request.URL)
	}
	return string(raw), finalURL, nil
}

var (
	reHTMLComments   = regexp.MustCompile(`(?s)<!--.*?-->`)
	reNoiseBlocks    = regexp.MustCompile(`(?is)<(script|style|noscript|svg|nav|footer|header|aside|iframe|form)\b[^>]*>.*?</(script|style|noscript|svg|nav|footer|header|aside|iframe|form)>`)
	reTitleTag       = regexp.MustCompile(`(?is)<title\b[^>]*>(.*?)</title>`)
	reStructuredNode = regexp.MustCompile(`(?is)<(h1|h2|h3|h4|dt|dd|summary|p|li)\b[^>]*>(.*?)</(h1|h2|h3|h4|dt|dd|summary|p|li)>`)
	reAnchorTag      = regexp.MustCompile(`(?is)<a\b[^>]*href\s*=\s*(?:"([^"]+)"|'([^']+)'|([^\s>]+))[^>]*>(.*?)</a>`)
	reAnyTag         = regexp.MustCompile(`(?s)<[^>]+>`)
	reWhitespace     = regexp.MustCompile(`\s+`)
)

// cleanHTMLFragment removes nested tags, decodes entities, and normalizes whitespace.
func cleanHTMLFragment(fragment string) string {
	text := reAnyTag.ReplaceAllString(fragment, " ")
	text = html.UnescapeString(text)
	text = sanitizeNullBytes(text)
	text = reWhitespace.ReplaceAllString(text, " ")
	return strings.TrimSpace(text)
}

// extractKnowledgeDraftsFromHTML strips boilerplate elements from rawHTML and
// converts headings, FAQ pairs, and body paragraphs into structured draft entries.
func extractKnowledgeDraftsFromHTML(rawHTML, sourceURL string) []CrawlDraftEntry {
	pageTitle := ""
	if m := reTitleTag.FindStringSubmatch(rawHTML); len(m) > 1 {
		pageTitle = clipRunes(cleanHTMLFragment(m[1]), 120)
	}

	cleaned := reHTMLComments.ReplaceAllString(rawHTML, " ")
	cleaned = reNoiseBlocks.ReplaceAllString(cleaned, " ")

	matches := reStructuredNode.FindAllStringSubmatch(cleaned, -1)
	type section struct {
		title  string
		blocks []string
	}

	sections := make([]section, 0, 12)
	current := section{title: pageTitle}

	flush := func() {
		body := strings.TrimSpace(strings.Join(current.blocks, "\n"))
		title := strings.TrimSpace(current.title)
		if title == "" {
			title = pageTitle
		}
		if title != "" && utf8.RuneCountInString(body) >= 12 {
			sections = append(sections, section{title: title, blocks: []string{body}})
		}
	}

	for _, m := range matches {
		if len(m) < 3 {
			continue
		}
		tag := strings.ToLower(m[1])
		text := cleanHTMLFragment(m[2])
		if text == "" {
			continue
		}
		switch tag {
		case "h1", "h2", "h3", "h4", "dt", "summary":
			flush()
			current = section{title: clipRunes(text, 120)}
		case "p", "li", "dd":
			if utf8.RuneCountInString(text) < 4 {
				continue
			}
			current.blocks = append(current.blocks, text)
		}
	}
	flush()

	// Fallback when the page has no structured heading/paragraph tags.
	if len(sections) == 0 {
		fallbackBody := clipRunes(cleanHTMLFragment(cleaned), 2000)
		fallbackTitle := pageTitle
		if fallbackTitle == "" {
			fallbackTitle = deriveFallbackTitleFromURL(sourceURL)
		}
		if fallbackTitle != "" && utf8.RuneCountInString(fallbackBody) >= 12 {
			sections = append(sections, section{title: fallbackTitle, blocks: []string{fallbackBody}})
		}
	}

	out := make([]CrawlDraftEntry, 0, len(sections))
	for _, sec := range sections {
		body := clipRunes(strings.Join(sec.blocks, "\n"), 3000)
		title := clipRunes(sec.title, 120)
		out = append(out, CrawlDraftEntry{
			Title:            title,
			Content:          body,
			QuestionExamples: buildQuestionExamples(title),
			SourceURL:        sourceURL,
		})
		if len(out) >= crawlMaxDraftEntries {
			break
		}
	}
	return out
}

// buildQuestionExamples generates newline-separated sample visitor queries from a section title.
func buildQuestionExamples(title string) string {
	clean := strings.TrimSpace(title)
	if clean == "" {
		return ""
	}
	if strings.HasSuffix(clean, "?") || strings.HasSuffix(clean, "？") {
		return clean
	}
	return clean + "\n关于" + clean + "的说明"
}

// deriveFallbackTitleFromURL derives a readable title from a URL path or host.
func deriveFallbackTitleFromURL(rawURL string) string {
	u, err := url.Parse(rawURL)
	if err != nil {
		return "网页知识条目"
	}
	seg := strings.Trim(u.Path, "/")
	if seg == "" {
		return u.Hostname()
	}
	parts := strings.Split(seg, "/")
	return clipRunes(parts[len(parts)-1], 80)
}

// normalizeCrawlURL strips fragments and normalizes trailing slashes for deduplication.
func normalizeCrawlURL(u *url.URL) string {
	cp := *u
	cp.Fragment = ""
	if cp.Path == "" {
		cp.Path = "/"
	}
	return cp.String()
}

// extractCandidateSubpageLinks finds same-host FAQ, help, docs, and pricing links
// in rawHTML to support bounded multi-page knowledge previews.
func extractCandidateSubpageLinks(rawHTML string, baseURL *url.URL, rootHost string) []string {
	matches := reAnchorTag.FindAllStringSubmatch(rawHTML, -1)
	priorityLinks := make([]string, 0, 8)
	seen := map[string]bool{}
	keywords := []string{"faq", "help", "support", "pricing", "price", "docs", "doc", "guide", "about", "refund", "billing", "contact", "帮助", "常见问题", "定价", "价格", "文档"}

	for _, m := range matches {
		href := firstNonEmpty(m[1], m[2], m[3])
		href = strings.TrimSpace(html.UnescapeString(href))
		if href == "" || strings.HasPrefix(href, "#") || strings.HasPrefix(strings.ToLower(href), "javascript:") || strings.HasPrefix(strings.ToLower(href), "mailto:") {
			continue
		}
		parsed, err := baseURL.Parse(href)
		if err != nil {
			continue
		}
		if parsed.Scheme != "http" && parsed.Scheme != "https" {
			continue
		}
		if !strings.EqualFold(parsed.Hostname(), rootHost) {
			continue
		}
		lowerPath := strings.ToLower(parsed.Path)
		if strings.HasSuffix(lowerPath, ".pdf") || strings.HasSuffix(lowerPath, ".zip") ||
			strings.HasSuffix(lowerPath, ".png") || strings.HasSuffix(lowerPath, ".jpg") ||
			strings.HasSuffix(lowerPath, ".jpeg") || strings.HasSuffix(lowerPath, ".svg") ||
			strings.HasSuffix(lowerPath, ".mp4") || strings.HasSuffix(lowerPath, ".css") ||
			strings.HasSuffix(lowerPath, ".js") {
			continue
		}
		norm := normalizeCrawlURL(parsed)
		if seen[norm] {
			continue
		}
		anchorText := strings.ToLower(cleanHTMLFragment(m[4]))
		haystack := lowerPath + " " + anchorText
		matched := false
		for _, kw := range keywords {
			if strings.Contains(haystack, kw) {
				matched = true
				break
			}
		}
		if matched {
			seen[norm] = true
			priorityLinks = append(priorityLinks, norm)
		}
	}
	return priorityLinks
}
