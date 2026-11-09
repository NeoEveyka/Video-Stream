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
	// Known working buildIDs — will auto-refresh if stale
	tpDefaultBuildID = "VT4CjFkjZLssEqZERq6H8"
	tpUserAgent      = "Mozilla/5.0 (Linux; Android 14; Pixel 8 Pro) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/130.0.6723.102 Mobile Safari/537.36"
)

// Known stable buildId candidates to try in order
var tpBuildIDCandidates = []string{
	"VT4CjFkjZLssEqZERq6H8",
	"5bD3UrB-aXMHtECBd6fH7",
	"gZSn5ZDpWB7M7PjdP49HS",
	"WJoI9lPFlBDGkQNmqSPAZ",
}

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
	if cur != "" {
		return cur
	}
	return tpDefaultBuildID
}

func (h *TikPornHandler) refreshBuildID(ctx context.Context) string {
	headers := map[string]string{
		"User-Agent": tpUserAgent,
		"Referer":    "https://tik.porn/",
		"Accept":     "text/html,application/xhtml+xml,application/json,*/*",
	}

	// Try fetching homepage via CF Worker to extract fresh buildId
	for _, targetURL := range []string{"https://tik.porn/", "https://tik.porn/search"} {
		workerURL := fmt.Sprintf("%s%s&referer=%s", config.CFWorkerProxyBase, url.QueryEscape(targetURL), url.QueryEscape("https://tik.porn/"))
		if resp, code, err := h.client.FastGet(ctx, workerURL, headers, 2*1024*1024); err == nil && code < 400 {
			match := regexp.MustCompile(`"buildId":"([^"]+)"`).FindStringSubmatch(string(resp))
			if len(match) >= 2 && match[1] != "" {
				h.mu.Lock()
				h.buildID = match[1]
				h.mu.Unlock()
				return match[1]
			}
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
	return fmt.Sprintf("%s%s&referer=%s", config.CFWorkerProxyBase, encoded, ref)
}

// ── FETCH HELPER: tries multiple buildId candidates ─────────────────────────

func (h *TikPornHandler) fetchJSON(ctx context.Context, targetURL string) ([]byte, error) {
	headers := map[string]string{
		"User-Agent": tpUserAgent,
		"Referer":    "https://tik.porn/",
		"Accept":     "application/json, text/plain, */*",
	}

	// 1. Via CF Worker Proxy
	workerURL := fmt.Sprintf("%s%s&referer=%s", config.CFWorkerProxyBase, url.QueryEscape(targetURL), url.QueryEscape("https://tik.porn/"))
	data, code, err := h.client.FastGet(ctx, workerURL, headers, 8*1024*1024)
	if err == nil && code < 400 && len(data) > 10 && strings.HasPrefix(strings.TrimSpace(string(data)), "{") {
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

// fetchSearchJSON tries multiple buildIds until one returns valid video data
func (h *TikPornHandler) fetchSearchJSON(ctx context.Context, query string, page int) ([]byte, error) {
	buildID := h.getBuildID(ctx)

	// Try current buildID first
	targetURL := fmt.Sprintf("https://tik.porn/_next/data/%s/search.json?s=%s&page=%d",
		buildID, url.QueryEscape(query), page)
	data, err := h.fetchJSON(ctx, targetURL)
	if err == nil && len(data) > 100 {
		var root map[string]interface{}
		if json.Unmarshal(data, &root) == nil {
			if props, ok := root["pageProps"].(map[string]interface{}); ok && props != nil {
				return data, nil
			}
		}
	}

	// Try other buildId candidates
	for _, bid := range tpBuildIDCandidates {
		if bid == buildID {
			continue
		}
		tURL := fmt.Sprintf("https://tik.porn/_next/data/%s/search.json?s=%s&page=%d",
			bid, url.QueryEscape(query), page)
		d, e := h.fetchJSON(ctx, tURL)
		if e != nil {
			continue
		}
		var root map[string]interface{}
		if json.Unmarshal(d, &root) == nil {
			if props, ok := root["pageProps"].(map[string]interface{}); ok && props != nil {
				// Update buildID with working one
				h.mu.Lock()
				h.buildID = bid
				h.mu.Unlock()
				return d, nil
			}
		}
	}

	// Last resort: refresh buildID from homepage and try again
	freshBID := h.refreshBuildID(ctx)
	if freshBID != buildID {
		tURL := fmt.Sprintf("https://tik.porn/_next/data/%s/search.json?s=%s&page=%d",
			freshBID, url.QueryEscape(query), page)
		d, e := h.fetchJSON(ctx, tURL)
		if e == nil && len(d) > 100 {
			return d, nil
		}
	}

	return nil, fmt.Errorf("all buildId candidates failed for query=%s", query)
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

	ctx, cancel := context.WithTimeout(r.Context(), 20*time.Second)
	defer cancel()

	// Map category to search query
	query := category
	lowerCat := strings.ToLower(category)
	if lowerCat == "all" || lowerCat == "trending" {
		query = "trending"
	} else if lowerCat == "latest" {
		query = "new"
	}

	body, err := h.fetchSearchJSON(ctx, query, page)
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
	ttl := 3 * time.Minute
	if len(videos) == 0 {
		ttl = 30 * time.Second
	}
	h.setCache(cacheKey, out, ttl)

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

	ctx, cancel := context.WithTimeout(r.Context(), 20*time.Second)
	defer cancel()

	buildID := h.getBuildID(ctx)
	targetURL := fmt.Sprintf("https://tik.porn/_next/data/%s/listing/models.json", buildID)
	body, err := h.fetchJSON(ctx, targetURL)

	// Try other buildIds if needed
	if err != nil || len(body) < 100 {
		for _, bid := range tpBuildIDCandidates {
			if bid == buildID {
				continue
			}
			altURL := fmt.Sprintf("https://tik.porn/_next/data/%s/listing/models.json", bid)
			d, e := h.fetchJSON(ctx, altURL)
			if e == nil && len(d) > 100 {
				body = d
				h.mu.Lock()
				h.buildID = bid
				h.mu.Unlock()
				err = nil
				break
			}
		}
	}

	if err != nil {
		fallbackModels := h.curatedModelsList(r)
		out, _ := json.Marshal(map[string]interface{}{
			"success": true,
			"total":   len(fallbackModels),
			"models":  fallbackModels,
			"source":  "curated",
		})
		w.Header().Set("Content-Type", "application/json")
		w.Write(out)
		return
	}

	var root map[string]interface{}
	if err := json.Unmarshal(body, &root); err != nil {
		fallbackModels := h.curatedModelsList(r)
		out, _ := json.Marshal(map[string]interface{}{
			"success": true,
			"total":   len(fallbackModels),
			"models":  fallbackModels,
			"source":  "curated",
		})
		w.Header().Set("Content-Type", "application/json")
		w.Write(out)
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
							break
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

						avatarURL := ""
						if img, ok := mMap["image"].(string); ok && img != "" {
							avatarURL = h.makeProxiedURL(r, img)
						} else {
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

	if len(modelsList) == 0 {
		modelsList = h.curatedModelsList(r)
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

// curatedModelsList returns a hardcoded list of popular tik.porn models as fallback
func (h *TikPornHandler) curatedModelsList(r *http.Request) []map[string]interface{} {
	names := []struct {
		name  string
		slug  string
		count int
	}{
		{"Lana Rhoades", "lana-rhoades", 323},
		{"Mia Khalifa", "mia-khalifa", 185},
		{"Riley Reid", "riley-reid", 412},
		{"Asa Akira", "asa-akira", 298},
		{"Dani Daniels", "dani-daniels", 267},
		{"Adrianna Savu", "adrianna-savu", 190},
		{"Alexis Pixie", "alexis-pixie", 178},
		{"Anissa Kate", "anissa-kate", 132},
		{"Aletta Ocean", "aletta-ocean", 310},
		{"Angela White", "angela-white", 445},
		{"Valentina Nappi", "valentina-nappi", 389},
		{"Abella Danger", "abella-danger", 521},
		{"Eva Elfie", "eva-elfie", 234},
		{"Mia Malkova", "mia-malkova", 198},
		{"Leah Gotti", "leah-gotti", 143},
	}
	result := []map[string]interface{}{}
	for _, m := range names {
		result = append(result, map[string]interface{}{
			"name":        m.name,
			"slug":        m.slug,
			"base_path":   "/" + m.slug,
			"avatar_url":  h.makeProxiedURL(r, fmt.Sprintf("https://image-cdn.tik.porn/model/%s/avatar.jpg", m.slug)),
			"video_count": m.count,
			"type":        "pornstar",
			"verified":    true,
		})
	}
	return result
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

	ctx, cancel := context.WithTimeout(r.Context(), 20*time.Second)
	defer cancel()

	buildID := h.getBuildID(ctx)
	body, err := h.fetchProfileJSON(ctx, slug, buildID)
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
		if img, ok := profileMap["image"].(string); ok && img != "" {
			avatarURL = h.makeProxiedURL(r, img)
		} else {
			avatarURL = h.makeProxiedURL(r, fmt.Sprintf("https://image-cdn.tik.porn/model/%s/avatar.jpg", slug))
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

	videos := h.parseProfileVideos(r, pageProps)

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

func (h *TikPornHandler) fetchProfileJSON(ctx context.Context, slug, buildID string) ([]byte, error) {
	candidates := append([]string{buildID}, tpBuildIDCandidates...)
	for _, bid := range candidates {
		targetURL := fmt.Sprintf("https://tik.porn/_next/data/%s/%s.json", bid, slug)
		d, e := h.fetchJSON(ctx, targetURL)
		if e != nil {
			continue
		}
		var root map[string]interface{}
		if json.Unmarshal(d, &root) == nil {
			if props, ok := root["pageProps"].(map[string]interface{}); ok && props != nil {
				if bid != buildID {
					h.mu.Lock()
					h.buildID = bid
					h.mu.Unlock()
				}
				return d, nil
			}
		}
	}
	return nil, fmt.Errorf("profile not found for slug=%s", slug)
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

	ctx, cancel := context.WithTimeout(r.Context(), 20*time.Second)
	defer cancel()

	body, err := h.fetchSearchJSON(ctx, q, page)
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

	related := []string{}
	pageProps, _ := root["pageProps"].(map[string]interface{})
	if pageProps != nil {
		if initRel, ok := pageProps["initialRelatedSearches"].(map[string]interface{}); ok {
			if rData, ok := initRel["data"].([]interface{}); ok {
				for _, rItem := range rData {
					if rMap, ok := rItem.(map[string]interface{}); ok {
						if term, ok := rMap["term"].(string); ok && term != "" {
							cleanTerm := strings.TrimPrefix(term, "#")
							if len(cleanTerm) > 0 {
								cleanTerm = strings.ToUpper(cleanTerm[:1]) + strings.ToLower(cleanTerm[1:])
								related = append(related, cleanTerm)
							}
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
	ttl := 5 * time.Minute
	if len(videos) == 0 {
		ttl = 30 * time.Second
	}
	h.setCache(cacheKey, out, ttl)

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

	defaultTrends := []string{
		"Indian", "Desi", "Trending", "Viral", "Teen", "POV", "Amateur", "Bikini",
		"Blowjob", "Cowgirl", "Interracial", "Solo", "Threesome", "Latina", "Russian",
		"Anal", "Cosplay", "Hardcore", "Milf", "Big Dick", "Petite",
	}

	ctx, cancel := context.WithTimeout(r.Context(), 10*time.Second)
	defer cancel()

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
									if len(cleanTerm) > 0 {
										cleanTerm = strings.ToUpper(cleanTerm[:1]) + strings.ToLower(cleanTerm[1:])
										liveTrends = append(liveTrends, cleanTerm)
									}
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

// ── INTERNAL PARSERS ─────────────────────────────────────────────────────────

func (h *TikPornHandler) parseVideos(req *http.Request, root map[string]interface{}) []map[string]interface{} {
	videos := []map[string]interface{}{}
	pageProps, _ := root["pageProps"].(map[string]interface{})
	if pageProps == nil {
		return videos
	}

	var rawList []interface{}

	// Format 1: initialListItems.data (search / browse results)
	if initList, ok := pageProps["initialListItems"].(map[string]interface{}); ok {
		if data, ok := initList["data"].([]interface{}); ok {
			rawList = data
		}
	}

	// Format 2: initialResults.data[].videos (category results)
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

	// Format 3: videos.data
	if len(rawList) == 0 {
		if vObj, ok := pageProps["videos"].(map[string]interface{}); ok {
			if vList, ok := vObj["data"].([]interface{}); ok {
				rawList = vList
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

func (h *TikPornHandler) parseProfileVideos(req *http.Request, pageProps map[string]interface{}) []map[string]interface{} {
	videos := []map[string]interface{}{}
	var rawList []interface{}

	// Try videos.data
	if vObj, ok := pageProps["videos"].(map[string]interface{}); ok {
		if vList, ok := vObj["data"].([]interface{}); ok {
			rawList = vList
		}
	}

	// Try initialListItems.data
	if len(rawList) == 0 {
		if initList, ok := pageProps["initialListItems"].(map[string]interface{}); ok {
			if data, ok := initList["data"].([]interface{}); ok {
				rawList = data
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
	if t, ok := vMap["title"].(string); ok && t != "" {
		title = t
	}

	// Poster / thumbnail — multiple possible fields
	posterURL := ""
	for _, key := range []string{"poster", "poster_url", "thumbnail_url", "image", "thumbnail", "preview"} {
		if p, ok := vMap[key].(string); ok && p != "" {
			posterURL = p
			break
		}
	}

	// Direct stream sources — try multiple structures
	var directVideoURL string
	var directHlsURL string

	// Structure 1: source.src
	if srcObj, ok := vMap["source"].(map[string]interface{}); ok {
		if s, ok := srcObj["src"].(string); ok && s != "" {
			if strings.Contains(s, ".m3u8") {
				directHlsURL = s
			} else {
				directVideoURL = s
			}
		}
	}

	// Structure 2: sources[] array
	if sources, ok := vMap["sources"].([]interface{}); ok {
		for _, s := range sources {
			if sMap, ok := s.(map[string]interface{}); ok {
				sURL, _ := sMap["src"].(string)
				sType, _ := sMap["type"].(string)
				if strings.Contains(sType, "mpegURL") || strings.Contains(sURL, ".m3u8") {
					if directHlsURL == "" {
						directHlsURL = sURL
					}
				} else if strings.Contains(sURL, ".mp4") && directVideoURL == "" {
					directVideoURL = sURL
				}
			}
		}
	}

	// Structure 3: direct_hls_url / direct_video_url
	if directHlsURL == "" {
		if s, ok := vMap["direct_hls_url"].(string); ok && s != "" {
			directHlsURL = s
		}
	}
	if directVideoURL == "" {
		if s, ok := vMap["direct_video_url"].(string); ok && s != "" {
			directVideoURL = s
		}
	}
	if directVideoURL == "" {
		if s, ok := vMap["video_url"].(string); ok && s != "" {
			directVideoURL = s
		}
	}

	// Try streams map
	if directVideoURL == "" && directHlsURL == "" {
		if streams, ok := vMap["streams"].(map[string]interface{}); ok {
			for _, v := range streams {
				if u, ok := v.(string); ok && u != "" {
					if strings.Contains(u, ".m3u8") {
						directHlsURL = u
					} else if strings.Contains(u, ".mp4") {
						directVideoURL = u
					}
				}
			}
		}
	}

	// No stream URL found — skip
	if directVideoURL == "" && directHlsURL == "" {
		return nil
	}

	// Creator info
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
				creatorSlug = strings.TrimPrefix(s, "/")
			}
			if img, ok := pMap["image"].(string); ok && img != "" {
				creatorAvatar = img
			}
		}
	}

	if creatorSlug == "" {
		for _, key := range []string{"creator_slug", "author_slug", "model_slug"} {
			if s, ok := vMap[key].(string); ok && s != "" {
				creatorSlug = s
				break
			}
		}
	}
	if creatorName == "TikPorn Creator" {
		for _, key := range []string{"creator_name", "author_name", "model_name"} {
			if n, ok := vMap[key].(string); ok && n != "" {
				creatorName = n
				creatorUsername = strings.ToLower(strings.ReplaceAll(n, " ", "_"))
				break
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

// ── CACHE HELPERS ────────────────────────────────────────────────────────────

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
