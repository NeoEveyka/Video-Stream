package handler

import (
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

	// 1. Instant Cache Hit (<0.1ms)
	if !forceRefresh {
		if cached, found := h.cache.Get(targetURL); found {
			elapsed := time.Since(start).Milliseconds()
			w.Header().Set("X-Cache", "HIT")
			w.Header().Set("X-Response-Time-Ms", fmt.Sprintf("%d", elapsed))
			log.Printf("⚡ [Extract CACHE HIT] in %dms: %s", elapsed, targetURL)
			_ = json.NewEncoder(w).Encode(cached)
			return
		}
	} else {
		h.cache.Delete(targetURL)
	}

	// 2. Perform Singleflight Coalesced Extraction
	isUniversalOnly := strings.HasPrefix(r.URL.Path, "/api/universal")
	resp, err, shared := h.cache.Do(targetURL, func() (*models.ExtractResponse, error) {
		if isUniversalOnly {
			return h.router.ExtractUniversal(r.Context(), targetURL)
		}
		return h.router.ExtractWithContext(r.Context(), targetURL)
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

	// 3. Resolve relative playable and thumbnail URLs to fully qualified URLs
	if resp != nil && resp.Success {
		scheme := "https"
		if proto := r.Header.Get("X-Forwarded-Proto"); proto != "" {
			scheme = proto
		} else if r.TLS == nil {
			scheme = "http"
		}
		// Rewrite relative or internal loopback URLs to public server hostname
		if strings.HasPrefix(resp.PlayableURL, "/") {
			resp.PlayableURL = fmt.Sprintf("%s://%s%s", scheme, r.Host, resp.PlayableURL)
		} else if strings.Contains(resp.PlayableURL, "127.0.0.1") || strings.Contains(resp.PlayableURL, "localhost") {
			if u, err := url.Parse(resp.PlayableURL); err == nil && u.Path != "" {
				resp.PlayableURL = fmt.Sprintf("%s://%s%s", scheme, r.Host, u.RequestURI())
			}
		}

		if strings.HasPrefix(resp.ThumbnailURL, "/") {
			resp.ThumbnailURL = fmt.Sprintf("%s://%s%s", scheme, r.Host, resp.ThumbnailURL)
		} else if strings.Contains(resp.ThumbnailURL, "127.0.0.1") || strings.Contains(resp.ThumbnailURL, "localhost") {
			if u, err := url.Parse(resp.ThumbnailURL); err == nil && u.Path != "" {
				resp.ThumbnailURL = fmt.Sprintf("%s://%s%s", scheme, r.Host, u.RequestURI())
			}
		}

		if resp.Subtitles != nil {
			for k, subURL := range resp.Subtitles {
				if strings.HasPrefix(subURL, "/") {
					resp.Subtitles[k] = fmt.Sprintf("%s://%s%s", scheme, r.Host, subURL)
				}
			}
		}

		if resp.Qualities != nil {
			for k, qURL := range resp.Qualities {
				if strings.HasPrefix(qURL, "/") {
					resp.Qualities[k] = fmt.Sprintf("%s://%s%s", scheme, r.Host, qURL)
				}
			}
		}

		h.cache.Set(targetURL, resp)
		if shared {
			w.Header().Set("X-Cache", "COALESCED")
		} else {
			w.Header().Set("X-Cache", "MISS")
		}
		log.Printf("🚀 [Extract %s] in %dms: %s -> %s (%s)", resp.Category, elapsed, targetURL, resp.Format, resp.Title)
	}

	_ = json.NewEncoder(w).Encode(resp)
}
