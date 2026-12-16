package server

import "testing"

// TestLoadEmbeddedCannedPresets 验证内嵌的 6 语种商务快捷回复模板完整性与非空字段约束。
func TestLoadEmbeddedCannedPresets(t *testing.T) {
	presets := loadEmbeddedCannedPresets()
	expectedLangs := []string{"en", "zh", "es", "ja", "ko", "pt"}
	for _, lang := range expectedLangs {
		items := presets[lang]
		if len(items) < 5 {
			t.Fatalf("expected at least 5 presets for lang=%s, got %d", lang, len(items))
		}
		for _, it := range items {
			if it.Key == "" || it.Title == "" || it.Content == "" {
				t.Fatalf("empty field in preset lang=%s item=%+v", lang, it)
			}
		}
	}
}
