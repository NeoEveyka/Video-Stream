package handler

import (
	"context"
	"encoding/json"
	"fmt"
	"log"
	"net/http"
	"net/url"
	"strings"
	"time"
	"url-video-stream-server/internal/cache"
	"url-video-stream-server/internal/extractor"
	"url-video-stream-server/internal/models"
)

type ExtractHandler struct {
	router *extractor.Router
	cache  *cache.MemoryCache
}

func NewExtractHandler(router *extractor.Router, cache *cache.MemoryCache) *ExtractHandler {
	return &ExtractHandler{
		router: router,
		cache:  cache,
	}
}

func (h *ExtractHandler) ServeHTTP(w http.ResponseWriter, r *http.Request) {
	start := time.Now()
	w.Header().Set("Content-Type", "application/json")
	w.Header().Set("Access-Control-Allow-Origin", "*")
	w.Header().Set("Access-Control-Allow-Methods", "GET, POST, OPTIONS")
	w.Header().Set("Access-Control-Allow-Headers", "*")
	w.Header().Set("Access-Control-Expose-Headers", "X-Cache, X-Response-Time-Ms")

	if r.Method == "OPTIONS" {
		w.WriteHeader(http.StatusOK)
		return
	}

	targetURL := ""
	forceRefresh := r.URL.Query().Get("refresh") == "true" || r.URL.Query().Get("force_refresh") == "true"
	if r.Method == "GET" {
		targetURL = r.URL.Query().Get("url")
	} else if r.Method == "POST" {
		var req models.ExtractRequest
		if err := json.NewDecoder(r.Body).Decode(&req); err == nil {
			targetURL = req.URL
			if req.Refresh {
				forceRefresh = true
			}
		}
		if targetURL == "" {
			targetURL = r.URL.Query().Get("url")
		}
	}

	targetURL = strings.TrimSpace(targetURL)
	if targetURL == "" {
		w.WriteHeader(http.StatusBadRequest)
		_ = json.NewEncoder(w).Encode(models.ExtractResponse{
			Success: false,
			Error:   "Missing target URL in query or request body",
		})
		return
	}

	isUniversalOnly := strings.HasPrefix(r.URL.Path, "/api/universal")
	cacheKey := targetURL
	if isUniversalOnly {
		cacheKey = "universal:" + targetURL
	}

	// 1. Instant Cache Hit (<0.1ms)
	if !forceRefresh {
		if cached, found := h.cache.Get(cacheKey); found {
			out := qualifyExtractResponse(r, cached)
			elapsed := time.Since(start).Milliseconds()
			w.Header().Set("X-Cache", "HIT")
			w.Header().Set("X-Response-Time-Ms", fmt.Sprintf("%d", elapsed))
			log.Printf("⚡ [Extract CACHE HIT] in %dms: %s", elapsed, targetURL)
			_ = json.NewEncoder(w).Encode(out)
			return
		}
	} else {
		h.cache.Delete(cacheKey)
	}

	// 2. Perform Singleflight Coalesced Extraction using a decoupled context
	// so one client disconnecting does not cancel extraction for other coalesced callers.
	resp, err, shared := h.cache.Do(cacheKey, func() (*models.ExtractResponse, error) {
		extractCtx, cancel := context.WithTimeout(context.Background(), 30*time.Second)
		defer cancel()
		if isUniversalOnly {
			return h.router.ExtractUniversal(extractCtx, targetURL)
		}
		return h.router.ExtractWithContext(extractCtx, targetURL)
	})

	elapsed := time.Since(start).Milliseconds()
	w.Header().Set("X-Response-Time-Ms", fmt.Sprintf("%d", elapsed))

	if err != nil && (resp == nil || !resp.Success) {
		w.Header().Set("X-Cache", "MISS")
		w.WriteHeader(http.StatusUnprocessableEntity)
		_ = json.NewEncoder(w).Encode(models.ExtractResponse{
			Success:     false,
			OriginalURL: targetURL,
			Error:       err.Error(),
			Message:     "Extraction failed",
		})
		log.Printf("❌ [Extract FAIL] in %dms: %s -> %v", elapsed, targetURL, err)
		return
	}

	// 3. Cache the raw host-independent response, then qualify URLs on a per-request copy
	if resp != nil && resp.Success {
		h.cache.Set(cacheKey, resp)
		resp = qualifyExtractResponse(r, resp)
		if shared {
			w.Header().Set("X-Cache", "COALESCED")
		} else {
			w.Header().Set("X-Cache", "MISS")
		}
		log.Printf("🚀 [Extract %s] in %dms: %s -> %s (%s)", resp.Category, elapsed, targetURL, resp.Format, resp.Title)
	}

	_ = json.NewEncoder(w).Encode(resp)
}

// qualifyExtractResponse returns a shallow-cloned ExtractResponse with relative or
// loopback URLs rewritten to the current request's public scheme and host.
func qualifyExtractResponse(r *http.Request, src *models.ExtractResponse) *models.ExtractResponse {
	if src == nil {
		return nil
	}
	out := *src

	scheme := "https"
	if proto := r.Header.Get("X-Forwarded-Proto"); proto != "" {
		scheme = proto
	} else if r.TLS == nil {
		scheme = "http"
	}

	rewriteURL := func(raw string) string {
		if strings.HasPrefix(raw, "/") {
			return fmt.Sprintf("%s://%s%s", scheme, r.Host, raw)
		}
		if strings.Contains(raw, "127.0.0.1") || strings.Contains(raw, "localhost") {
			if u, err := url.Parse(raw); err == nil && u.Path != "" {
				return fmt.Sprintf("%s://%s%s", scheme, r.Host, u.RequestURI())
			}
		}
		return raw
	}

	out.PlayableURL = rewriteURL(src.PlayableURL)
	out.ThumbnailURL = rewriteURL(src.ThumbnailURL)

	if src.Subtitles != nil {
		out.Subtitles = make(map[string]string, len(src.Subtitles))
		for k, subURL := range src.Subtitles {
			out.Subtitles[k] = rewriteURL(subURL)
		}
	}

	if src.Qualities != nil {
		out.Qualities = make(map[string]string, len(src.Qualities))
		for k, qURL := range src.Qualities {
			out.Qualities[k] = rewriteURL(qURL)
		}
	}

	return &out
}
