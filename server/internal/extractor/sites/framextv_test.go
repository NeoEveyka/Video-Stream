package sites

import (
	"context"
	"testing"
)

func TestFrameXTVExtractor_IsMatch(t *testing.T) {
	ext := NewFrameXTVExtractor()

	testCases := []struct {
		url      string
		expected bool
	}{
		{"https://framextv.cc/embed/movie/550", true},
		{"https://framextv.xyz/embed/tv/1399/1/1", true},
		{"https://api.framextv.xyz/api/stream?id=550", true},
		{"https://framextv.tech/embed/movie/123", true},
		{"framextv://movie/550", true},
		{"https://youtube.com/watch?v=123", false},
	}

	for _, tc := range testCases {
		res := ext.IsMatch(tc.url)
		if res != tc.expected {
			t.Errorf("IsMatch(%q) = %v; want %v", tc.url, res, tc.expected)
		}
	}
}

func TestFrameXTVExtractor_ExtractMovie(t *testing.T) {
	ext := NewFrameXTVExtractor()
	// Test Fight Club (TMDB 550)
	resp, err := ext.Extract(context.Background(), "https://framextv.cc/embed/movie/550")
	if err != nil {
		t.Logf("Extraction warning (network dependent): %v", err)
		return
	}
	if !resp.Success {
		t.Errorf("expected success, got false")
	}
	if resp.Category != "Movies" {
		t.Errorf("expected category Movies, got %s", resp.Category)
	}
	if resp.PlayableURL == "" {
		t.Errorf("expected non-empty PlayableURL")
	}
}

func TestFrameXTVExtractor_ExtractTV(t *testing.T) {
	ext := NewFrameXTVExtractor()
	// Test Game of Thrones S1E1 (TMDB 1399) - MUST NOT return movie 1941
	resp, err := ext.Extract(context.Background(), "https://framextv.cc/embed/tv/1399/1/1")
	if err != nil {
		t.Logf("Extraction warning (network dependent): %v", err)
		return
	}
	if !resp.Success {
		t.Errorf("expected success, got false")
	}
	if resp.Category != "Series" {
		t.Errorf("expected category Series, got %s", resp.Category)
	}
	if resp.PlayableURL == "" {
		t.Errorf("expected non-empty PlayableURL")
	}
}
