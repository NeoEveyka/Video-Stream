package extractor

import (
	"strings"
	"testing"
	"time"
	"url-video-stream-server/internal/config"
	"url-video-stream-server/internal/models"
)

func TestDirectMediaFastPath(t *testing.T) {
	cfg := &config.Config{Port: "8080"}
	router := NewRouter(cfg)

	urls := []string{
		"https://example.com/videos/sample.mp4",
		"https://example.com/live/master.m3u8",
		"https://example.com/clip.webm",
		"https://example.com/stream.mkv",
	}

	for _, u := range urls {
		start := time.Now()
		res, err := router.Extract(u)
		duration := time.Since(start)

		if err != nil {
			t.Fatalf("unexpected error for %s: %v", u, err)
		}
		if res == nil || !res.Success {
			t.Fatalf("expected success for %s", u)
		}
		if res.PlayableURL != u {
			t.Fatalf("expected playable URL %s, got %s", u, res.PlayableURL)
		}
		if duration > 10*time.Millisecond {
			t.Fatalf("fast-path too slow: took %v", duration)
		}
	}
}

func TestSanitizeCodecAV1ToH264(t *testing.T) {
	cfg := &config.Config{Port: "8080"}
	router := NewRouter(cfg)

	resp := &models.ExtractResponse{
		Success:     true,
		PlayableURL: "https://example.com/video._TPL_.av1.mp4.m3u8",
		Qualities: map[string]string{
			"1080p": "https://example.com/video.1080p.av1.mp4.m3u8",
			"720p":  "https://example.com/video.720p.h264.mp4.m3u8",
		},
	}

	router.sanitizeResponse(resp)

	if resp.PlayableURL != "https://example.com/video._TPL_.h264.mp4.m3u8" {
		t.Fatalf("expected .h264. in PlayableURL, got: %s", resp.PlayableURL)
	}
	if resp.Qualities["1080p"] != "https://example.com/video.1080p.h264.mp4.m3u8" {
		t.Fatalf("expected .h264. in 1080p quality, got: %s", resp.Qualities["1080p"])
	}
}

func TestExtractorsMatching(t *testing.T) {
	cfg := &config.Config{Port: "8080"}
	router := NewRouter(cfg)

	tests := []struct {
		url      string
		expected string
	}{
		{"https://www.pornhub.com/view_video.php?viewkey=6a9c254ce4272", "pornhub"},
		{"https://xhamster.com/videos/test-video-xh123", "xhamster"},
		{"https://www.xvideos.com/video123/sample", "xvideos"},
		{"https://vimeo.com/76979871", "vimeo"},
		{"https://hubstream.art/#mlxku3", "hubstream"},
		{"https://t.me/c/12345/6789", "telegram"},
		{"https://desitales2.com/videos/test-video", "kvs"},
		{"https://kamareels2.com/video/123/test", "kvs"},
		{"https://xvideos.party/video-slug", "kvs"},
		{"https://fapnado.com/videos/123/test", "kvs"},
		{"https://mykamababa.com/milf-video", "desitube"},
		{"https://www.mykamababa.com/hardcore-fucking-in-indian-xxx-video/", "desitube"},
		{"https://desiuncut.net/video-slug", "desitube"},
	}

	for _, tt := range tests {
		matched := false
		for _, ext := range router.extractors {
			if ext.IsMatch(tt.url) {
				if ext.Name() == tt.expected {
					matched = true
					break
				}
			}
		}
		if !matched {
			t.Errorf("expected URL %s to match %s", tt.url, tt.expected)
		}
	}
}

func TestPornhubExtractionLive(t *testing.T) {
	cfg := &config.Config{Port: "8080"}
	router := NewRouter(cfg)

	url := "https://www.pornhub.org/view_video.php?viewkey=6a9c254ce4272"
	res, err := router.Extract(url)
	if err != nil {
		t.Skipf("skipping live network test (domain may be blocked by ISP): %v", err)
		return
	}

	if res == nil || !res.Success {
		t.Fatalf("expected successful extraction")
	}

	if res.Format != "m3u8" {
		t.Errorf("expected format m3u8, got: %s", res.Format)
	}

	if !strings.Contains(res.PlayableURL, "workers.dev") && !strings.Contains(res.PlayableURL, ".m3u8") {
		t.Errorf("expected PlayableURL to be wrapped HLS stream, got: %s", res.PlayableURL)
	}

	if res.Title == "" {
		t.Errorf("expected non-empty Title")
	}

	t.Logf("Extracted Title: %s", res.Title)
	t.Logf("Playable URL: %s", res.PlayableURL)
	t.Logf("Format: %s", res.Format)
	t.Logf("Qualities count: %d", len(res.Qualities))
	for k, v := range res.Qualities {
		t.Logf("  Quality [%s]: %s", k, v)
	}
}

func TestHotPicExtraction(t *testing.T) {
	cfg := &config.Config{Port: "8080"}
	router := NewRouter(cfg)

	// 1. Direct stream fast path (< 1ms)
	directUrl := "https://videos.kiwi99.space/videos/Jazzlike-Version9711/14dcvj7.mp4"
	start := time.Now()
	res, err := router.Extract(directUrl)
	elapsed := time.Since(start)

	if err != nil {
		t.Fatalf("unexpected error: %v", err)
	}
	if res == nil || !res.Success {
		t.Fatalf("expected success")
	}
	if res.PlayableURL != directUrl {
		t.Errorf("expected %s, got %s", directUrl, res.PlayableURL)
	}
	if elapsed > 10*time.Millisecond {
		t.Errorf("expected direct resolution <10ms, took %v", elapsed)
	}
	if res.Category != "18+ / Adult" {
		t.Errorf("expected 18+ / Adult, got %s", res.Category)
	}
	if res.Headers["Referer"] != "https://hotpic2.cc/" {
		t.Errorf("expected HotPic referer, got %s", res.Headers["Referer"])
	}

	// 2. Web page live extraction
	pageUrl := "https://hotpic2.cc/video/14dcvj7"
	res2, err2 := router.Extract(pageUrl)
	if err2 != nil {
		t.Skipf("skipping live network test: %v", err2)
		return
	}
	if res2 != nil && res2.Success {
		if !strings.Contains(res2.PlayableURL, ".mp4") {
			t.Errorf("expected .mp4 playable URL, got %s", res2.PlayableURL)
		}
		t.Logf("HotPic extracted title: %s", res2.Title)
		t.Logf("HotPic playable URL: %s", res2.PlayableURL)
		t.Logf("HotPic thumbnail: %s", res2.ThumbnailURL)
	}
}


