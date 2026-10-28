package cache

import (
	"strings"
	"sync"
	"time"
	"url-video-stream-server/internal/models"
)

type cacheItem struct {
	response  *models.ExtractResponse
	expiresAt time.Time
}

// call represents an in-flight or completed singleflight call
type call struct {
	wg  sync.WaitGroup
	val *models.ExtractResponse
	err error
}

// MemoryCache provides thread-safe in-memory caching with singleflight deduplication and auto-eviction
type MemoryCache struct {
	mu       sync.RWMutex
	items    map[string]cacheItem
	sfMu     sync.Mutex
	inFlight map[string]*call
	maxItems int
}

func NewMemoryCache(_ time.Duration) *MemoryCache {
	c := &MemoryCache{
		items:    make(map[string]cacheItem, 1024),
		inFlight: make(map[string]*call),
		maxItems: 25000,
	}
	// Background cleanup routine every 3 minutes
	go c.startCleanup(3 * time.Minute)
	return c
}

// TTLForURL determines intelligent TTL based on domain and token lifetime characteristics
func TTLForURL(targetURL string) time.Duration {
	lower := strings.ToLower(targetURL)

	// Rapidly expiring token sites (tokens die in 8-15m)
	if strings.Contains(lower, "phncdn") || strings.Contains(lower, "pornhub") || strings.Contains(lower, "terabox") || strings.Contains(lower, "auntymaza") || strings.Contains(lower, "luluvido") || strings.Contains(lower, "tnmr.org") {
		return 8 * time.Minute
	}

	// Direct static video links
	if strings.HasSuffix(lower, ".mp4") || strings.HasSuffix(lower, ".webm") || strings.HasSuffix(lower, ".mkv") {
		return 24 * time.Hour
	}

	// Long-lived stream manifests & other scrapers
	return 2 * time.Hour
}

func (c *MemoryCache) Get(key string) (*models.ExtractResponse, bool) {
	c.mu.RLock()
	item, exists := c.items[key]
	c.mu.RUnlock()

	if !exists {
		return nil, false
	}

	if time.Now().After(item.expiresAt) {
		c.mu.Lock()
		delete(c.items, key)
		c.mu.Unlock()
		return nil, false
	}

	return item.response, true
}

func (c *MemoryCache) Set(key string, resp *models.ExtractResponse) {
	if resp == nil || !resp.Success {
		return
	}

	ttl := TTLForURL(key)

	c.mu.Lock()
	// Prevent unbounded memory growth
	if len(c.items) >= c.maxItems {
		// Evict 10% oldest/random entries
		count := 0
		for k := range c.items {
			delete(c.items, k)
			count++
			if count > c.maxItems/10 {
				break
			}
		}
	}

	c.items[key] = cacheItem{
		response:  resp,
		expiresAt: time.Now().Add(ttl),
	}
	c.mu.Unlock()
}

func (c *MemoryCache) Delete(key string) {
	c.mu.Lock()
	delete(c.items, key)
	c.mu.Unlock()
}

// Do executes and deduplicates duplicate simultaneous requests for the same key (Singleflight).
// If 100 requests arrive simultaneously for the exact same URL, only 1 extraction executes; the rest receive the coalesced result.
func (c *MemoryCache) Do(key string, fn func() (*models.ExtractResponse, error)) (*models.ExtractResponse, error, bool) {
	c.sfMu.Lock()
	if c.inFlight == nil {
		c.inFlight = make(map[string]*call)
	}
	if g, ok := c.inFlight[key]; ok {
		c.sfMu.Unlock()
		g.wg.Wait()
		return g.val, g.err, true // shared = true
	}

	g := new(call)
	g.wg.Add(1)
	c.inFlight[key] = g
	c.sfMu.Unlock()

	g.val, g.err = fn()
	g.wg.Done()

	c.sfMu.Lock()
	delete(c.inFlight, key)
	c.sfMu.Unlock()

	return g.val, g.err, false // shared = false
}

func (c *MemoryCache) startCleanup(interval time.Duration) {
	ticker := time.NewTicker(interval)
	for range ticker.C {
		c.mu.Lock()
		now := time.Now()
		for k, v := range c.items {
			if now.After(v.expiresAt) {
				delete(c.items, k)
			}
		}
		c.mu.Unlock()
	}
}
