package telegram

import (
	"context"
	"encoding/json"
	"net/http"
	"net/url"
	"strings"
	"time"
	"unicode"
)

// needsChineseTranslation 判断访客文本是否以非中文外语为主（含至少 3 个非汉字字母且汉字占比低于 20%）。
func needsChineseTranslation(text string) bool {
	hanCount := 0
	foreignLetters := 0
	for _, r := range text {
		if unicode.Is(unicode.Han, r) {
			hanCount++
		} else if unicode.IsLetter(r) {
			foreignLetters++
		}
	}
	if foreignLetters < 3 {
		return false
	}
	total := hanCount + foreignLetters
	return total > 0 && float64(hanCount)/float64(total) < 0.2
}

// TranslateForeignToChinese 将英文及其他外语客服消息翻译为简体中文；中文原文直接跳过，超时或异常时返回空串不阻断主推送流程。
func TranslateForeignToChinese(ctx context.Context, raw string) string {
	clean := strings.TrimSpace(raw)
	if clean == "" || !needsChineseTranslation(clean) {
		return ""
	}
	runes := []rune(clean)
	if len(runes) > 800 {
		clean = string(runes[:800])
	}
	reqCtx, cancel := context.WithTimeout(ctx, 3500*time.Millisecond)
	defer cancel()

	endpoint := "https://translate.googleapis.com/translate_a/single?client=gtx&sl=auto&tl=zh-CN&dt=t&q=" + url.QueryEscape(clean)
	req, err := http.NewRequestWithContext(reqCtx, http.MethodGet, endpoint, nil)
	if err != nil {
		return ""
	}
	req.Header.Set("User-Agent", "KeenChatTranslate/1.0")
	resp, err := (&http.Client{Timeout: 4 * time.Second}).Do(req)
	if err != nil {
		return ""
	}
	defer resp.Body.Close()
	if resp.StatusCode < 200 || resp.StatusCode >= 300 {
		return ""
	}

	var parsed []any
	if err := json.NewDecoder(resp.Body).Decode(&parsed); err != nil || len(parsed) == 0 {
		return ""
	}
	segs, ok := parsed[0].([]any)
	if !ok {
		return ""
	}
	var sb strings.Builder
	for _, item := range segs {
		pair, ok := item.([]any)
		if !ok || len(pair) == 0 {
			continue
		}
		if part, ok := pair[0].(string); ok {
			sb.WriteString(part)
		}
	}
	translated := strings.TrimSpace(sb.String())
	if translated == "" || strings.EqualFold(translated, clean) {
		return ""
	}
	return SanitizeOpsText(translated, 600)
}
