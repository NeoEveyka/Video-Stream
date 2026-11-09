package handler

import (
	"context"
	"encoding/json"
	"fmt"
	"net/http"
	"net/url"
	"regexp"
	"strconv"
	"strings"
	"sync"
	"time"

	"url-video-stream-server/internal/config"
	"url-video-stream-server/internal/httpx"
	"url-video-stream-server/internal/proxy"
)

const (
	tpDefaultBuildID = "VT4CjFkjZLssEqZERq6H8"
	tpUserAgent      = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/130.0.0.0 Safari/537.36"
)

type tpCacheEntry struct {
	data      []byte
	expiresAt time.Time
}

type TikPornHandler struct {
	client      *httpx.Client
	streamProxy *proxy.StreamProxy

	mu      sync.RWMutex
	cache   map[string]tpCacheEntry
	buildID string
}

func NewTikPornHandler(streamProxy *proxy.StreamProxy) *TikPornHandler {
	return &TikPornHandler{
		client:      httpx.DefaultClient,
		streamProxy: streamProxy,
		cache:       make(map[string]tpCacheEntry),
		buildID:     tpDefaultBuildID,
	}
}

// ── BUILD ID RESOLVER ────────────────────────────────────────────────────────

func (h *TikPornHandler) getBuildID(ctx context.Context) string {
	h.mu.RLock()
	cur := h.buildID
	h.mu.RUnlock()
	if cur != "" && cur != tpDefaultBuildID {
		return cur
	}

	headers := map[string]string{
		"User-Agent": tpUserAgent,
		"Referer":    "https://tik.porn/",
		"Accept":     "text/html,application/xhtml+xml,application/json,*/*",
	}

	// Fetch homepage to extract dynamic buildId
	workerURL := fmt.Sprintf("%s%s&referer=%s", config.CFWorkerProxyBase, url.QueryEscape("https://tik.porn/"), url.QueryEscape("https://tik.porn/"))
	if resp, code, err := h.client.FastGet(ctx, workerURL, headers, 2*1024*1024); err == nil && code < 400 {
		match := regexp.MustCompile(`"buildId":"([^"]+)"`).FindStringSubmatch(string(resp))
		if len(match) >= 2 && match[1] != "" {
			h.mu.Lock()
			h.buildID = match[1]
			h.mu.Unlock()
			return match[1]
		}
	}
	return tpDefaultBuildID
}

// ── PROXY URL BUILDER ────────────────────────────────────────────────────────

func (h *TikPornHandler) makeProxiedURL(req *http.Request, rawURL string) string {
	if rawURL == "" {
		return ""
	}
	encoded := url.QueryEscape(rawURL)
	ref := url.QueryEscape("https://tik.porn/")
	// Use CF Worker proxy directly for high availability & global CDN speeds
	return fmt.Sprintf("%s%s&referer=%s", config.CFWorkerProxyBase, encoded, ref)
}

// ── FETCH HELPER (CF WORKER EDGE / DIRECT FAILOVER) ─────────────────────────

func (h *TikPornHandler) fetchJSON(ctx context.Context, targetURL string) ([]byte, error) {
	headers := map[string]string{
		"User-Agent": tpUserAgent,
		"Referer":    "https://tik.porn/",
		"Accept":     "application/json, text/plain, */*",
	}

	// 1. Fetch via Edge Worker (bypasses ISP & datacenter blocks)
	workerURL := fmt.Sprintf("%s%s&referer=%s", config.CFWorkerProxyBase, url.QueryEscape(targetURL), url.QueryEscape("https://tik.porn/"))
	data, code, err := h.client.FastGet(ctx, workerURL, headers, 8*1024*1024)
	if err == nil && code < 400 && len(data) > 0 && strings.HasPrefix(strings.TrimSpace(string(data)), "{") {
		return data, nil
	}

	// 2. Direct fallback
	dirData, dirCode, dErr := h.client.FastGet(ctx, targetURL, headers, 8*1024*1024)
	if dErr != nil || dirCode >= 400 {
		if err != nil {
			return nil, err
		}
		return nil, fmt.Errorf("upstream returned %d", dirCode)
	}
	return dirData, nil
}

// ── SERVE FEED (/api/tikporn/feed) ──────────────────────────────────────────

func (h *TikPornHandler) ServeFeed(w http.ResponseWriter, r *http.Request) {
	setCorsHeaders(w)
	if r.Method == "OPTIONS" {
		w.WriteHeader(http.StatusOK)
		return
	}

	category := strings.TrimSpace(r.URL.Query().Get("category"))
	if category == "" {
		category = "trending"
	}
	pageStr := r.URL.Query().Get("page")
	page := 1
	if p, err := strconv.Atoi(pageStr); err == nil && p > 0 {
		page = p
	}

	cacheKey := fmt.Sprintf("feed:%s:%d", strings.ToLower(category), page)
	if data := h.getFromCache(cacheKey); data != nil {
		w.Header().Set("Content-Type", "application/json")
		w.Header().Set("X-Cache", "HIT")
		w.Write(data)
		return
	}

	ctx, cancel := context.WithTimeout(r.Context(), 15*time.Second)
	defer cancel()

	buildID := h.getBuildID(ctx)

	// Map category to search query
	query := category
	lowerCat := strings.ToLower(category)
	if lowerCat == "all" || lowerCat == "trending" {
		query = "trending"
	} else if lowerCat == "latest" {
		query = "latest"
	}

	targetURL := fmt.Sprintf("https://tik.porn/_next/data/%s/search.json?s=%s&page=%d", buildID, url.QueryEscape(query), page)
	body, err := h.fetchJSON(ctx, targetURL)
	if err != nil {
		http.Error(w, fmt.Sprintf(`{"success":false,"error":"%v"}`, err), http.StatusBadGateway)
		return
	}

	var root map[string]interface{}
	if err := json.Unmarshal(body, &root); err != nil {
		http.Error(w, `{"success":false,"error":"failed to parse upstream json"}`, http.StatusBadGateway)
		return
	}

	videos := h.parseVideos(r, root)

	respMap := map[string]interface{}{
		"success":  true,
		"category": category,
		"page":     page,
		"total":    len(videos),
		"videos":   videos,
	}

	out, _ := json.Marshal(respMap)
	h.setCache(cacheKey, out, 3*time.Minute)

	w.Header().Set("Content-Type", "application/json")
	w.Write(out)
}

// ── SERVE MODELS (/api/tikporn/models) ──────────────────────────────────────

func (h *TikPornHandler) ServeModels(w http.ResponseWriter, r *http.Request) {
	setCorsHeaders(w)
	if r.Method == "OPTIONS" {
		w.WriteHeader(http.StatusOK)
		return
	}

	cacheKey := "models:all"
	if data := h.getFromCache(cacheKey); data != nil {
		w.Header().Set("Content-Type", "application/json")
		w.Header().Set("X-Cache", "HIT")
		w.Write(data)
		return
	}

	ctx, cancel := context.WithTimeout(r.Context(), 15*time.Second)
	defer cancel()

	buildID := h.getBuildID(ctx)
	targetURL := fmt.Sprintf("https://tik.porn/_next/data/%s/listing/models.json", buildID)
	body, err := h.fetchJSON(ctx, targetURL)
	if err != nil {
		http.Error(w, fmt.Sprintf(`{"success":false,"error":"%v"}`, err), http.StatusBadGateway)
		return
	}

	var root map[string]interface{}
	if err := json.Unmarshal(body, &root); err != nil {
		http.Error(w, `{"success":false,"error":"failed to parse upstream json"}`, http.StatusBadGateway)
		return
	}

	modelsList := []map[string]interface{}{}
	pageProps, _ := root["pageProps"].(map[string]interface{})
	if pageProps != nil {
		initialList, _ := pageProps["initialListItems"].(map[string]interface{})
		if initialList != nil {
			dataObj, _ := initialList["data"].(map[string]interface{})
			if dataObj != nil {
				if modelsRaw, ok := dataObj["models"].([]interface{}); ok {
					for i, m := range modelsRaw {
						if i >= 60 {
							break // Top 60 models
						}
						mMap, ok := m.(map[string]interface{})
						if !ok {
							continue
						}
						name, _ := mMap["name"].(string)
						basePath, _ := mMap["basePath"].(string)
						videoCount, _ := mMap["videoCount"].(float64)
						mType, _ := mMap["type"].(string)

						slug := strings.TrimPrefix(basePath, "/")
						if slug == "" {
							slug = strings.ToLower(strings.ReplaceAll(name, " ", "-"))
						}

						// Model avatar pattern on image-cdn.tik.porn
						avatarURL := ""
						if img, ok := mMap["image"].(string); ok && img != "" {
							avatarURL = h.makeProxiedURL(r, img)
						} else {
							// Construct known image-cdn pattern or proxy via search
							avatarURL = h.makeProxiedURL(r, fmt.Sprintf("https://image-cdn.tik.porn/model/%s/avatar.jpg", slug))
						}

						modelsList = append(modelsList, map[string]interface{}{
							"name":        name,
							"slug":        slug,
							"base_path":   basePath,
							"avatar_url":  avatarURL,
							"video_count": int(videoCount),
							"type":        mType,
							"verified":    true,
						})
					}
				}
			}
		}
	}

	respMap := map[string]interface{}{
		"success": true,
		"total":   len(modelsList),
		"models":  modelsList,
	}

	out, _ := json.Marshal(respMap)
	h.setCache(cacheKey, out, 30*time.Minute)

	w.Header().Set("Content-Type", "application/json")
	w.Write(out)
}

// ── SERVE PROFILE (/api/tikporn/profile) ────────────────────────────────────

func (h *TikPornHandler) ServeProfile(w http.ResponseWriter, r *http.Request) {
	setCorsHeaders(w)
	if r.Method == "OPTIONS" {
		w.WriteHeader(http.StatusOK)
		return
	}

	slug := strings.TrimSpace(r.URL.Query().Get("slug"))
	if slug == "" {
		http.Error(w, `{"success":false,"error":"missing slug query parameter"}`, http.StatusBadRequest)
		return
	}
	slug = strings.TrimPrefix(slug, "/")

	cacheKey := fmt.Sprintf("profile:%s", slug)
	if data := h.getFromCache(cacheKey); data != nil {
		w.Header().Set("Content-Type", "application/json")
		w.Header().Set("X-Cache", "HIT")
		w.Write(data)
		return
	}

	ctx, cancel := context.WithTimeout(r.Context(), 15*time.Second)
	defer cancel()

	buildID := h.getBuildID(ctx)
	targetURL := fmt.Sprintf("https://tik.porn/_next/data/%s/%s.json", buildID, slug)
	body, err := h.fetchJSON(ctx, targetURL)
	if err != nil {
		http.Error(w, fmt.Sprintf(`{"success":false,"error":"%v"}`, err), http.StatusBadGateway)
		return
	}

	var root map[string]interface{}
	if err := json.Unmarshal(body, &root); err != nil {
		http.Error(w, `{"success":false,"error":"failed to parse upstream json"}`, http.StatusBadGateway)
		return
	}

	pageProps, _ := root["pageProps"].(map[string]interface{})
	if pageProps == nil {
		http.Error(w, `{"success":false,"error":"missing pageProps"}`, http.StatusNotFound)
		return
	}

	profileMap, _ := pageProps["profile"].(map[string]interface{})
	name := slug
	avatarURL := ""
	likes := 0
	numVideos := 0
	followers := 0
	bio := ""

	if profileMap != nil {
		if n, ok := profileMap["name"].(string); ok {
			name = n
		}
		if img, ok := profileMap["image"].(string); ok {
			avatarURL = h.makeProxiedURL(r, img)
		}
		if l, ok := profileMap["likes"].(float64); ok {
			likes = int(l)
		}
		if nv, ok := profileMap["numVideos"].(float64); ok {
			numVideos = int(nv)
		}
		if f, ok := profileMap["followers"].(float64); ok {
			followers = int(f)
		}
		if d, ok := profileMap["description"].(string); ok {
			bio = d
		}
	}

	// Parse profile videos
	videos := []map[string]interface{}{}
	if vObj, ok := pageProps["videos"].(map[string]interface{}); ok {
		if vList, ok := vObj["data"].([]interface{}); ok {
			for _, item := range vList {
				if vMap, ok := item.(map[string]interface{}); ok {
					v := h.formatVideoItem(r, vMap)
					if v != nil {
						videos = append(videos, v)
					}
				}
			}
		}
	}

	respMap := map[string]interface{}{
		"success": true,
		"profile": map[string]interface{}{
			"name":        name,
			"slug":        slug,
			"avatar_url":  avatarURL,
			"likes":       likes,
			"num_videos":  numVideos,
			"followers":   followers,
			"description": bio,
			"verified":    true,
		},
		"total":  len(videos),
		"videos": videos,
	}

	out, _ := json.Marshal(respMap)
	h.setCache(cacheKey, out, 5*time.Minute)

	w.Header().Set("Content-Type", "application/json")
	w.Write(out)
}

// ── SERVE SEARCH (/api/tikporn/search) ──────────────────────────────────────

func (h *TikPornHandler) ServeSearch(w http.ResponseWriter, r *http.Request) {
	setCorsHeaders(w)
	if r.Method == "OPTIONS" {
		w.WriteHeader(http.StatusOK)
		return
	}

	q := strings.TrimSpace(r.URL.Query().Get("q"))
	if q == "" {
		q = "trending"
	}
	pageStr := r.URL.Query().Get("page")
	page := 1
	if p, err := strconv.Atoi(pageStr); err == nil && p > 0 {
		page = p
	}

	cacheKey := fmt.Sprintf("search:%s:%d", strings.ToLower(q), page)
	if data := h.getFromCache(cacheKey); data != nil {
		w.Header().Set("Content-Type", "application/json")
		w.Header().Set("X-Cache", "HIT")
		w.Write(data)
		return
	}

	ctx, cancel := context.WithTimeout(r.Context(), 15*time.Second)
	defer cancel()

	buildID := h.getBuildID(ctx)
	targetURL := fmt.Sprintf("https://tik.porn/_next/data/%s/search.json?s=%s&page=%d", buildID, url.QueryEscape(q), page)
	body, err := h.fetchJSON(ctx, targetURL)
	if err != nil {
		http.Error(w, fmt.Sprintf(`{"success":false,"error":"%v"}`, err), http.StatusBadGateway)
		return
	}

	var root map[string]interface{}
	if err := json.Unmarshal(body, &root); err != nil {
		http.Error(w, `{"success":false,"error":"failed to parse upstream json"}`, http.StatusBadGateway)
		return
	}

	videos := h.parseVideos(r, root)

	// Extract related search suggestions
	related := []string{}
	pageProps, _ := root["pageProps"].(map[string]interface{})
	if pageProps != nil {
		if initRel, ok := pageProps["initialRelatedSearches"].(map[string]interface{}); ok {
			if rData, ok := initRel["data"].([]interface{}); ok {
				for _, rItem := range rData {
					if rMap, ok := rItem.(map[string]interface{}); ok {
						if term, ok := rMap["term"].(string); ok && term != "" {
							cleanTerm := strings.TrimPrefix(term, "#")
							cleanTerm = strings.Title(strings.ToLower(cleanTerm))
							related = append(related, cleanTerm)
						}
					}
				}
			}
		}
	}

	respMap := map[string]interface{}{
		"success":          true,
		"query":            q,
		"page":             page,
		"total":            len(videos),
		"videos":           videos,
		"related_searches": related,
	}

	out, _ := json.Marshal(respMap)
	h.setCache(cacheKey, out, 5*time.Minute)

	w.Header().Set("Content-Type", "application/json")
	w.Write(out)
}

// ── SERVE TRENDS (/api/tikporn/trends) ──────────────────────────────────────

func (h *TikPornHandler) ServeTrends(w http.ResponseWriter, r *http.Request) {
	setCorsHeaders(w)
	if r.Method == "OPTIONS" {
		w.WriteHeader(http.StatusOK)
		return
	}

	cacheKey := "trends:active"
	if data := h.getFromCache(cacheKey); data != nil {
		w.Header().Set("Content-Type", "application/json")
		w.Header().Set("X-Cache", "HIT")
		w.Write(data)
		return
	}

	// Curated & live trends from tik.porn
	defaultTrends := []string{
		"Indian", "Desi", "Trending", "Viral", "Teen", "POV", "Amateur", "Bikini",
		"Blowjob", "Cowgirl", "Interracial", "Solo", "Threesome", "Latina", "Russian",
		"Anal", "Cosplay", "Hardcore", "Milf", "Big Dick", "Petite",
	}

	ctx, cancel := context.WithTimeout(r.Context(), 10*time.Second)
	defer cancel()

	// Try extracting real-time trends from tik.porn search.json?s=trending
	buildID := h.getBuildID(ctx)
	targetURL := fmt.Sprintf("https://tik.porn/_next/data/%s/search.json?s=trending&page=1", buildID)
	if body, err := h.fetchJSON(ctx, targetURL); err == nil {
		var root map[string]interface{}
		if jsonErr := json.Unmarshal(body, &root); jsonErr == nil {
			pageProps, _ := root["pageProps"].(map[string]interface{})
			if pageProps != nil {
				if initRel, ok := pageProps["initialRelatedSearches"].(map[string]interface{}); ok {
					if rData, ok := initRel["data"].([]interface{}); ok && len(rData) > 0 {
						liveTrends := []string{}
						for _, rItem := range rData {
							if rMap, ok := rItem.(map[string]interface{}); ok {
								if term, ok := rMap["term"].(string); ok && term != "" {
									cleanTerm := strings.TrimPrefix(term, "#")
									cleanTerm = strings.Title(strings.ToLower(cleanTerm))
									liveTrends = append(liveTrends, cleanTerm)
								}
							}
						}
						if len(liveTrends) > 0 {
							defaultTrends = liveTrends
						}
					}
				}
			}
		}
	}

	respMap := map[string]interface{}{
		"success": true,
		"trends":  defaultTrends,
	}

	out, _ := json.Marshal(respMap)
	h.setCache(cacheKey, out, 30*time.Minute)

	w.Header().Set("Content-Type", "application/json")
	w.Write(out)
}

// ── INTERNAL PARSERS ────────────────────────────────────────────────────────

func (h *TikPornHandler) parseVideos(req *http.Request, root map[string]interface{}) []map[string]interface{} {
	videos := []map[string]interface{}{}
	pageProps, _ := root["pageProps"].(map[string]interface{})
	if pageProps == nil {
		return videos
	}

	var rawList []interface{}
	// Format 1: initialListItems.data (search results)
	if initList, ok := pageProps["initialListItems"].(map[string]interface{}); ok {
		if data, ok := initList["data"].([]interface{}); ok {
			rawList = data
		}
	}

	// Format 2: initialResults.data[].videos
	if len(rawList) == 0 {
		if initRes, ok := pageProps["initialResults"].(map[string]interface{}); ok {
			if data, ok := initRes["data"].([]interface{}); ok {
				for _, d := range data {
					if dMap, ok := d.(map[string]interface{}); ok {
						if vList, ok := dMap["videos"].([]interface{}); ok {
							rawList = append(rawList, vList...)
						}
					}
				}
			}
		}
	}

	for _, item := range rawList {
		if vMap, ok := item.(map[string]interface{}); ok {
			if v := h.formatVideoItem(req, vMap); v != nil {
				videos = append(videos, v)
			}
		}
	}

	return videos
}

func (h *TikPornHandler) formatVideoItem(req *http.Request, vMap map[string]interface{}) map[string]interface{} {
	videoID := ""
	if vid, ok := vMap["video_id"].(string); ok {
		videoID = vid
	} else if vid, ok := vMap["id"].(float64); ok {
		videoID = fmt.Sprintf("%.0f", vid)
	} else if vid, ok := vMap["id"].(string); ok {
		videoID = vid
	}
	if videoID == "" {
		return nil
	}

	title := fmt.Sprintf("TikPorn Reel #%s", videoID)
	if meta, ok := vMap["metadata"].(map[string]interface{}); ok {
		if t, ok := meta["title"].(string); ok && t != "" {
			title = t
		}
	}

	// Poster / thumbnail
	posterURL := ""
	if p, ok := vMap["poster"].(string); ok && p != "" {
		posterURL = p
	} else if p, ok := vMap["poster_url"].(string); ok && p != "" {
		posterURL = p
	} else if p, ok := vMap["thumbnail_url"].(string); ok && p != "" {
		posterURL = p
	}

	// Direct stream sources
	var directVideoURL string
	var directHlsURL string

	if srcObj, ok := vMap["source"].(map[string]interface{}); ok {
		if s, ok := srcObj["src"].(string); ok && s != "" {
			directVideoURL = s
		}
	}

	if sources, ok := vMap["sources"].([]interface{}); ok {
		for _, s := range sources {
			if sMap, ok := s.(map[string]interface{}); ok {
				sURL, _ := sMap["src"].(string)
				sType, _ := sMap["type"].(string)
				if strings.Contains(sType, "mpegURL") || strings.Contains(sURL, ".m3u8") {
					directHlsURL = sURL
				} else if strings.Contains(sURL, ".mp4") && directVideoURL == "" {
					directVideoURL = sURL
				}
			}
		}
	}

	if directVideoURL == "" && directHlsURL == "" {
		return nil
	}

	// Creator / Model
	creatorName := "TikPorn Creator"
	creatorUsername := "tikporn"
	creatorSlug := ""
	creatorAvatar := ""

	if pornstars, ok := vMap["pornstars"].([]interface{}); ok && len(pornstars) > 0 {
		if pMap, ok := pornstars[0].(map[string]interface{}); ok {
			if n, ok := pMap["name"].(string); ok && n != "" {
				creatorName = n
				creatorUsername = strings.ToLower(strings.ReplaceAll(n, " ", "_"))
			}
			if s, ok := pMap["slug"].(string); ok && s != "" {
				creatorSlug = s
			}
			if img, ok := pMap["image"].(string); ok && img != "" {
				creatorAvatar = img
			}
		}
	}

	if creatorAvatar == "" && creatorSlug != "" {
		creatorAvatar = fmt.Sprintf("https://image-cdn.tik.porn/model/%s/avatar.jpg", creatorSlug)
	}

	duration := 0
	if d, ok := vMap["duration"].(float64); ok {
		duration = int(d)
	}
	likes := 0
	if l, ok := vMap["likes"].(float64); ok {
		likes = int(l)
	}
	views := 0
	if v, ok := vMap["views"].(float64); ok {
		views = int(v)
	}

	// Proxied URLs ensure 100% playback on Indian ISPs (Jio 5G / Airtel)
	proxiedVideoURL := h.makeProxiedURL(req, directVideoURL)
	proxiedHlsURL := h.makeProxiedURL(req, directHlsURL)
	proxiedPosterURL := h.makeProxiedURL(req, posterURL)
	proxiedAvatarURL := h.makeProxiedURL(req, creatorAvatar)

	return map[string]interface{}{
		"id":               videoID,
		"title":            title,
		"video_url":        proxiedVideoURL,
		"direct_video_url": directVideoURL,
		"hls_url":          proxiedHlsURL,
		"direct_hls_url":   directHlsURL,
		"poster_url":       proxiedPosterURL,
		"creator_name":     creatorName,
		"creator_username": creatorUsername,
		"creator_slug":     creatorSlug,
		"creator_avatar":   proxiedAvatarURL,
		"likes":            likes,
		"views":            views,
		"duration":         duration,
	}
}

// ── CACHE HELPERS ───────────────────────────────────────────────────────────

func (h *TikPornHandler) getFromCache(key string) []byte {
	h.mu.RLock()
	defer h.mu.RUnlock()
	if entry, ok := h.cache[key]; ok {
		if time.Now().Before(entry.expiresAt) {
			return entry.data
		}
	}
	return nil
}

func (h *TikPornHandler) setCache(key string, data []byte, ttl time.Duration) {
	h.mu.Lock()
	defer h.mu.Unlock()
	h.cache[key] = tpCacheEntry{
		data:      data,
		expiresAt: time.Now().Add(ttl),
	}
}

func setCorsHeaders(w http.ResponseWriter) {
	w.Header().Set("Access-Control-Allow-Origin", "*")
	w.Header().Set("Access-Control-Allow-Methods", "GET, HEAD, OPTIONS")
	w.Header().Set("Access-Control-Allow-Headers", "*")
}
