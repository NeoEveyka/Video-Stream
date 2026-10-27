package httpx

import (
	"context"
	"crypto/tls"
	"errors"
	"fmt"
	"io"
	"net"
	"net/http"
	"sync"
	"time"
)

var (
	// BufferPool pools 64KB byte slices for zero-allocation streaming
	BufferPool = sync.Pool{
		New: func() interface{} {
			b := make([]byte, 64*1024)
			return &b
		},
	}

	// LargeBufferPool pools 256KB byte slices for high-bitrate video proxying
	LargeBufferPool = sync.Pool{
		New: func() interface{} {
			b := make([]byte, 256*1024)
			return &b
		},
	}

	// DefaultClient is a globally tuned, high-throughput, DNS-cached HTTP client for HTML/API extraction
	DefaultClient *Client

	// StreamingClient is dedicated to unbounded, zero-timeout high-bandwidth video chunk and segment streaming
	StreamingClient *Client
)

// dnsCacheEntry holds cached IP addresses and expiration
type dnsCacheEntry struct {
	addrs     []string
	expiresAt time.Time
}

// dnsCache provides thread-safe in-memory caching of DNS resolutions (5-minute TTL)
type dnsCache struct {
	mu      sync.RWMutex
	entries map[string]dnsCacheEntry
}

var globalDNS = &dnsCache{
	entries: make(map[string]dnsCacheEntry),
}

func (d *dnsCache) lookup(ctx context.Context, host string) ([]string, error) {
	d.mu.RLock()
	if entry, ok := d.entries[host]; ok && time.Now().Before(entry.expiresAt) {
		d.mu.RUnlock()
		return entry.addrs, nil
	}
	d.mu.RUnlock()

	// Perform actual lookup
	addrs, err := net.DefaultResolver.LookupHost(ctx, host)
	if err != nil {
		return nil, err
	}

	d.mu.Lock()
	d.entries[host] = dnsCacheEntry{
		addrs:     addrs,
		expiresAt: time.Now().Add(5 * time.Minute),
	}
	d.mu.Unlock()

	return addrs, nil
}

func init() {
	DefaultClient = NewClient(ClientConfig{
		MaxIdleConns:        2000,
		MaxIdleConnsPerHost: 500,
		IdleConnTimeout:     180 * time.Second,
		ConnectTimeout:      3 * time.Second,
		RequestTimeout:      10 * time.Second,
	})

	StreamingClient = NewClient(ClientConfig{
		MaxIdleConns:        5000,
		MaxIdleConnsPerHost: 1000,
		IdleConnTimeout:     300 * time.Second,
		ConnectTimeout:      5 * time.Second,
		RequestTimeout:      -1, // -1 = unbounded (0 timeout) for continuous video streaming
	})
}

// ClientConfig holds network transport tuning knobs
type ClientConfig struct {
	MaxIdleConns        int
	MaxIdleConnsPerHost int
	IdleConnTimeout     time.Duration
	ConnectTimeout      time.Duration
	RequestTimeout      time.Duration
}

// Client wraps an optimized http.Client with DNS caching, racing, and zero-copy streaming
type Client struct {
	httpClient *http.Client
	transport  *http.Transport
}

// NewClient creates a hyper-speed pooled HTTP client with custom DNS caching
func NewClient(cfg ClientConfig) *Client {
	if cfg.MaxIdleConns == 0 {
		cfg.MaxIdleConns = 2000
	}
	if cfg.MaxIdleConnsPerHost == 0 {
		cfg.MaxIdleConnsPerHost = 500
	}
	if cfg.IdleConnTimeout == 0 {
		cfg.IdleConnTimeout = 180 * time.Second
	}
	if cfg.ConnectTimeout == 0 {
		cfg.ConnectTimeout = 3 * time.Second
	}
	timeout := cfg.RequestTimeout
	if timeout < 0 {
		timeout = 0 // Unbounded for streaming!
	} else if timeout == 0 {
		timeout = 10 * time.Second
	}

	dialer := &net.Dialer{
		Timeout:   cfg.ConnectTimeout,
		KeepAlive: 60 * time.Second,
		DualStack: true,
	}

	// Custom cached DialContext with Happy Eyeballs fallback
	cachedDialContext := func(ctx context.Context, network, addr string) (net.Conn, error) {
		host, port, splitErr := net.SplitHostPort(addr)
		if splitErr == nil {
			if ip := net.ParseIP(host); ip == nil {
				if ips, err := globalDNS.lookup(ctx, host); err == nil && len(ips) > 0 {
					// Try first cached IP
					for _, ipStr := range ips {
						target := net.JoinHostPort(ipStr, port)
						conn, dialErr := dialer.DialContext(ctx, network, target)
						if dialErr == nil {
							return conn, nil
						}
					}
				}
			}
		}
		return dialer.DialContext(ctx, network, addr)
	}

	transport := &http.Transport{
		DialContext:           cachedDialContext,
		MaxIdleConns:          cfg.MaxIdleConns,
		MaxIdleConnsPerHost:   cfg.MaxIdleConnsPerHost,
		MaxConnsPerHost:       2000,
		IdleConnTimeout:       cfg.IdleConnTimeout,
		TLSHandshakeTimeout:   4 * time.Second,
		ExpectContinueTimeout: 1 * time.Second,
		ResponseHeaderTimeout: 15 * time.Second,
		WriteBufferSize:       128 * 1024,
		ReadBufferSize:        128 * 1024,
		DisableCompression:    false,
		ForceAttemptHTTP2:     true,
		TLSClientConfig: &tls.Config{
			InsecureSkipVerify: true, // Required for certain edge mirrors and CDN proxies
			ClientSessionCache: tls.NewLRUClientSessionCache(2000),
		},
	}

	return &Client{
		httpClient: &http.Client{
			Transport: transport,
			Timeout:   timeout,
		},
		transport: transport,
	}
}

// HTTPClient returns the underlying raw *http.Client
func (c *Client) HTTPClient() *http.Client {
	return c.httpClient
}

// FastGet fetches a URL and reads up to maxBytes (or all if maxBytes <= 0)
func (c *Client) FastGet(ctx context.Context, targetURL string, headers map[string]string, maxBytes int64) ([]byte, int, error) {
	req, err := http.NewRequestWithContext(ctx, "GET", targetURL, nil)
	if err != nil {
		return nil, 0, err
	}

	req.Header.Set("User-Agent", "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36")
	req.Header.Set("Accept", "text/html,application/xhtml+xml,application/xml;q=0.9,image/avif,image/webp,*/*;q=0.8")
	req.Header.Set("Accept-Language", "en-US,en;q=0.9")

	for k, v := range headers {
		req.Header.Set(k, v)
	}

	resp, err := c.httpClient.Do(req)
	if err != nil {
		return nil, 0, err
	}
	defer resp.Body.Close()

	var reader io.Reader = resp.Body
	if maxBytes > 0 {
		reader = io.LimitReader(resp.Body, maxBytes)
	}

	data, err := io.ReadAll(reader)
	if err != nil {
		return nil, resp.StatusCode, err
	}

	return data, resp.StatusCode, nil
}

// CandidateRequest defines a candidate in a parallel race
type CandidateRequest struct {
	URL     string
	Headers map[string]string
}

// RaceResult holds output from a parallel race
type RaceResult struct {
	WinnerURL  string
	Body       []byte
	StatusCode int
	Latency    time.Duration
	Err        error
}

// RaceFetch runs candidate requests in parallel goroutines and returns the FIRST valid responder immediately.
// Any remaining candidate connections are promptly canceled.
func (c *Client) RaceFetch(
	ctx context.Context,
	candidates []CandidateRequest,
	validator func(statusCode int, body []byte) bool,
) (*RaceResult, error) {
	if len(candidates) == 0 {
		return nil, errors.New("no candidates to race")
	}

	raceCtx, cancel := context.WithCancel(ctx)
	defer cancel()

	resultChan := make(chan *RaceResult, len(candidates))
	var wg sync.WaitGroup

	for _, cand := range candidates {
		wg.Add(1)
		go func(cr CandidateRequest) {
			defer wg.Done()
			start := time.Now()

			data, code, err := c.FastGet(raceCtx, cr.URL, cr.Headers, 4*1024*1024)
			latency := time.Since(start)

			if err == nil && (validator == nil || validator(code, data)) {
				select {
				case resultChan <- &RaceResult{
					WinnerURL:  cr.URL,
					Body:       data,
					StatusCode: code,
					Latency:    latency,
					Err:        nil,
				}:
					cancel() // Stop all other competitors immediately
				case <-raceCtx.Done():
				}
				return
			}

			// Report non-fatal error if race context still active
			select {
			case resultChan <- &RaceResult{
				WinnerURL:  cr.URL,
				StatusCode: code,
				Latency:    latency,
				Err:        err,
			}:
			case <-raceCtx.Done():
			}
		}(cand)
	}

	// Closer goroutine
	go func() {
		wg.Wait()
		close(resultChan)
	}()

	var lastErr error
	for res := range resultChan {
		if res.Err == nil && (validator == nil || validator(res.StatusCode, res.Body)) {
			return res, nil
		}
		if res.Err != nil {
			lastErr = res.Err
		} else {
			lastErr = fmt.Errorf("candidate %s returned status %d", res.WinnerURL, res.StatusCode)
		}
	}

	if lastErr == nil {
		lastErr = errors.New("all race candidates failed")
	}
	return nil, lastErr
}
