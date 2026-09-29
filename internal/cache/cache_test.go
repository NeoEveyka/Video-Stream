package cache

import (
	"sync"
	"sync/atomic"
	"testing"
	"time"
	"url-video-stream-server/internal/models"
)

func TestCacheSetAndGet(t *testing.T) {
	c := NewMemoryCache(30 * time.Minute)

	url := "https://example.com/video.mp4"
	resp := &models.ExtractResponse{
		Success:     true,
		PlayableURL: url,
	}

	c.Set(url, resp)

	cached, found := c.Get(url)
	if !found {
		t.Fatalf("expected cache hit")
	}
	if cached.PlayableURL != url {
		t.Fatalf("expected %s, got %s", url, cached.PlayableURL)
	}
}

func TestSingleflightDeduplication(t *testing.T) {
	c := NewMemoryCache(30 * time.Minute)

	var executionCount int64
	url := "https://example.com/heavy-scrape"

	var wg sync.WaitGroup
	workers := 10

	for i := 0; i < workers; i++ {
		wg.Add(1)
		go func() {
			defer wg.Done()
			res, err, _ := c.Do(url, func() (*models.ExtractResponse, error) {
				// Simulate heavy network scrape
				time.Sleep(50 * time.Millisecond)
				atomic.AddInt64(&executionCount, 1)
				return &models.ExtractResponse{
					Success:     true,
					PlayableURL: "https://example.com/stream.m3u8",
				}, nil
			})
			if err != nil || res == nil || !res.Success {
				t.Errorf("expected success")
			}
		}()
	}

	wg.Wait()

	count := atomic.LoadInt64(&executionCount)
	if count != 1 {
		t.Fatalf("expected exactly 1 execution through singleflight, got %d", count)
	}
}

func TestDynamicTTL(t *testing.T) {
	phTTL := TTLForURL("https://www.pornhub.com/view_video.php?viewkey=123")
	if phTTL != 8*time.Minute {
		t.Fatalf("expected 8m TTL for pornhub, got %v", phTTL)
	}

	mp4TTL := TTLForURL("https://example.com/video.mp4")
	if mp4TTL != 24*time.Hour {
		t.Fatalf("expected 24h TTL for direct mp4, got %v", mp4TTL)
	}

	genericTTL := TTLForURL("https://xhamster.com/videos/123")
	if genericTTL != 2*time.Hour {
		t.Fatalf("expected 2h TTL for standard stream, got %v", genericTTL)
	}
}
