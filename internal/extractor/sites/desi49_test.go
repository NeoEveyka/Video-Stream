package sites_test

import (
	"context"
	"testing"
	"time"
	"url-video-stream-server/internal/extractor/sites"
)

func TestDesi49Extractor(t *testing.T) {
	ext := sites.NewDesi49Extractor()
	if !ext.IsMatch("https://www.desi49.nl/punjabi-actress-meetii-kalher-viral-video/") {
		t.Fatalf("expected IsMatch to return true")
	}

	ctx, cancel := context.WithTimeout(context.Background(), 10*time.Second)
	defer cancel()

	res, err := ext.Extract(ctx, "https://www.desi49.nl/punjabi-actress-meetii-kalher-viral-video/")
	if err != nil {
		t.Fatalf("Extract failed: %v", err)
	}

	if !res.Success {
		t.Fatalf("expected success to be true")
	}

	if res.PlayableURL == "" {
		t.Fatalf("expected non-empty PlayableURL")
	}

	t.Logf("Extracted Title: %s", res.Title)
	t.Logf("Extracted PlayableURL: %s", res.PlayableURL)
	t.Logf("Extracted Thumbnail: %s", res.ThumbnailURL)
	t.Logf("NeedsProxy: %v", res.NeedsProxy)
	t.Logf("Category: %s", res.Category)
}
