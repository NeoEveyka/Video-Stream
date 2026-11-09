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

var tpBuildIDCandidates = []string{
	"VT4CjFkjZLssEqZERq6H8",
	"5bD3UrB-aXMHtECBd6fH7",
	"gZSn5ZDpWB7M7PjdP49HS",
	"WJoI9lPFlBDGkQNmqSPAZ",
}

var tpVerifiedAvatars = map[string]string{
	"reiraqx":         "https://image-cdn.tik.porn/user/4522/4522323/avatar.jpg?ver=1",
	"lana-rhoades":    "https://image-cdn.tik.porn/model/6/6108/avatar.jpg",
	"adrianna-savu":   "https://image-cdn.tik.porn/model/68/68476/avatar.jpg",
	"dani-daniels":    "https://image-cdn.tik.porn/model/4/4305/avatar.jpg",
	"asa-akira":       "https://image-cdn.tik.porn/model/1/1105/avatar.jpg",
	"riley-reid":      "https://image-cdn.tik.porn/model/7/7105/avatar.jpg",
	"mia-malkova":     "https://image-cdn.tik.porn/model/6/6205/avatar.jpg",
	"abella-danger":   "https://image-cdn.tik.porn/model/1/1005/avatar.jpg",
	"brandi-love":     "https://image-cdn.tik.porn/model/2/2305/avatar.jpg",
	"elsa-jean":       "https://image-cdn.tik.porn/model/3/3405/avatar.jpg",
	"emily-willis":    "https://image-cdn.tik.porn/model/3/3505/avatar.jpg",
	"alexis-pixie":    "https://image-cdn.tik.porn/model/1/1305/avatar.jpg",
	"gabbie-carter":   "https://image-cdn.tik.porn/model/4/4105/avatar.jpg",
	"anissa-kate":     "https://image-cdn.tik.porn/model/1/1205/avatar.jpg",
	"angela-white":    "https://image-cdn.tik.porn/model/4/4366/avatar.jpg",
	"mia-khalifa":     "https://image-cdn.tik.porn/model/6/6205/avatar.jpg",
	"aletta-ocean":    "https://image-cdn.tik.porn/model/1/1005/avatar.jpg",
	"valentina-nappi": "https://image-cdn.tik.porn/model/9/9105/avatar.jpg",
	"eva-elfie":       "https://image-cdn.tik.porn/model/3/3105/avatar.jpg",
	"brattygbaby":     "https://apiv2.tik.porn/video/avatar/pornstar/62637.jpg",
	"zuribellarose":   "https://image-cdn.tik.porn/model/60/60194/avatar.jpg",
	"katieslilwrld":   "https://apiv2.tik.porn/video/avatar/pornstar/52088.jpg",
	"x-bubblebunny-x": "https://apiv2.tik.porn/video/avatar/pornstar/55364.jpg",
	"piapowa":         "https://apiv2.tik.porn/video/avatar/pornstar/42057.jpg",
	"livy-mae":        "https://apiv2.tik.porn/video/avatar/pornstar/51157.jpg",
	"sara-calixto":    "https://apiv2.tik.porn/video/avatar/pornstar/51521.jpg",
	"abodyforplay":    "https://apiv2.tik.porn/video/avatar/pornstar/60453.jpg",
	"svperdone":       "https://apiv2.tik.porn/video/avatar/pornstar/49960.jpg",
	"babebellalynn":   "https://image-cdn.tik.porn/model/47/47461/avatar.jpg",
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

	for _, targetURL := range []string{"https://tik.porn/", "https://tik.porn/search"} {
		if resp, code, err := h.client.FastGet(ctx, targetURL, headers, 2*1024*1024); err == nil && code < 400 {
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

// ── CLEAN URL (NO BROKEN CF PROXY) ──────────────────────────────────────────

func (h *TikPornHandler) makeProxiedURL(req *http.Request, rawURL string) string {
	return strings.TrimSpace(rawURL)
}

// ── FETCH HELPER (DIRECT FIRST WITH FALLBACK) ───────────────────────────────

func (h *TikPornHandler) fetchJSON(ctx context.Context, targetURL string) ([]byte, error) {
	headers := map[string]string{
		"User-Agent": tpUserAgent,
		"Referer":    "https://tik.porn/",
		"Accept":     "application/json, text/plain, */*",
	}

	// 1. Direct fetch FIRST from Render to tik.porn (Works 200 OK!)
	dirData, dirCode, dErr := h.client.FastGet(ctx, targetURL, headers, 8*1024*1024)
	if dErr == nil && dirCode < 400 && len(dirData) > 10 && strings.HasPrefix(strings.TrimSpace(string(dirData)), "{") {
		return dirData, nil
	}

	// 2. CF Worker only as fallback
	workerURL := fmt.Sprintf("%s%s&referer=%s", config.CFWorkerProxyBase, url.QueryEscape(targetURL), url.QueryEscape("https://tik.porn/"))
	data, code, err := h.client.FastGet(ctx, workerURL, headers, 8*1024*1024)
	if err == nil && code < 400 && len(data) > 10 && strings.HasPrefix(strings.TrimSpace(string(data)), "{") {
		return data, nil
	}

	if dErr != nil {
		return nil, dErr
	}
	return nil, fmt.Errorf("upstream returned %d", dirCode)
}

func (h *TikPornHandler) fetchSearchJSON(ctx context.Context, query string, page int) ([]byte, error) {
	buildID := h.getBuildID(ctx)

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
				h.mu.Lock()
				h.buildID = bid
				h.mu.Unlock()
				return d, nil
			}
		}
	}

	freshBID := h.refreshBuildID(ctx)
	if freshBID != buildID {
		tURL := fmt.Sprintf("https://tik.porn/_next/data/%s/search.json?s=%s&page=%d",
			freshBID, url.QueryEscape(query), page)
		d, e := h.fetchJSON(ctx, tURL)
		if e == nil && len(d) > 100 {
			return d, nil
		}
	}

	return nil, fmt.Errorf("search failed for query=%s", query)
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

	query := category
	lowerCat := strings.ToLower(category)
	if lowerCat == "all" || lowerCat == "trending" {
		query = "trending"
	} else if lowerCat == "latest" {
		query = "new"
	}

	var videos []map[string]interface{}
	seenIDs := make(map[string]bool)

	// 1. FOR FEED (ALL, TRENDING, LATEST): FIRST FETCH RICH HOMEPAGE VIDEOS WITH DIRECT STREAMS & REAL TITLES!
	if lowerCat == "all" || lowerCat == "trending" || lowerCat == "latest" {
		homeHeaders := map[string]string{
			"User-Agent": tpUserAgent,
			"Referer":    "https://tik.porn/",
			"Accept":     "text/html,application/xhtml+xml,application/json,*/*",
		}
		if homeBytes, code, hErr := h.client.FastGet(ctx, "https://tik.porn/", homeHeaders, 4*1024*1024); hErr == nil && code < 400 {
			scriptRe := regexp.MustCompile(`(?s)<script id="__NEXT_DATA__"[^>]*>(.*?)</script>`)
			if m := scriptRe.FindStringSubmatch(string(homeBytes)); len(m) >= 2 {
				var homeRoot map[string]interface{}
				if json.Unmarshal([]byte(m[1]), &homeRoot) == nil {
					if props, ok := homeRoot["props"].(map[string]interface{})["pageProps"].(map[string]interface{}); ok {
						homeVideos := h.parseVideos(r, map[string]interface{}{"pageProps": props})
						for _, hv := range homeVideos {
							if id, ok := hv["id"].(string); ok && !seenIDs[id] {
								seenIDs[id] = true
								videos = append(videos, hv)
							}
						}
					}
				}
			}
		}

		// Also supplement with top featured models' videos (reiraqx, brattygbaby, lana-rhoades, zuribellarose)
		buildID := h.getBuildID(ctx)
		featuredModels := []string{"reiraqx", "brattygbaby", "zuribellarose", "lana-rhoades", "katieslilwrld"}
		for _, creatorSlug := range featuredModels {
			if profData, pErr := h.fetchProfileJSON(ctx, creatorSlug, buildID); pErr == nil {
				var profRoot map[string]interface{}
				if json.Unmarshal(profData, &profRoot) == nil {
					if pp, ok := profRoot["pageProps"].(map[string]interface{}); ok {
						cVideos := h.parseProfileVideos(r, pp)
						for _, cv := range cVideos {
							if id, ok := cv["id"].(string); ok && !seenIDs[id] {
								seenIDs[id] = true
								videos = append(videos, cv)
							}
						}
					}
				}
			}
			if len(videos) >= 40 {
				break
			}
		}
	}

	// 2. Fetch category / search JSON to enrich catalog with more videos
	body, err := h.fetchSearchJSON(ctx, query, page)
	if err == nil {
		var root map[string]interface{}
		if json.Unmarshal(body, &root) == nil {
			searchVideos := h.parseVideos(r, root)
			for _, sv := range searchVideos {
				if id, ok := sv["id"].(string); ok && !seenIDs[id] {
					seenIDs[id] = true
					videos = append(videos, sv)
				}
			}
		}
	}

	// Interleave / mix videos by creator so no consecutive videos share the same creator
	videos = mixVideosByCreator(videos)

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

// ── MIX / INTERLEAVE VIDEOS BY CREATOR (ROUND-ROBIN) ───────────────────────

func mixVideosByCreator(videos []map[string]interface{}) []map[string]interface{} {
	if len(videos) <= 1 {
		return videos
	}
	byCreator := make(map[string][]map[string]interface{})
	var creatorOrder []string

	for _, v := range videos {
		creatorKey := "unknown"
		if c, ok := v["creator_slug"].(string); ok && c != "" {
			creatorKey = c
		} else if c, ok := v["creator_name"].(string); ok && c != "" {
			creatorKey = c
		}
		if _, exists := byCreator[creatorKey]; !exists {
			creatorOrder = append(creatorOrder, creatorKey)
		}
		byCreator[creatorKey] = append(byCreator[creatorKey], v)
	}

	var mixed []map[string]interface{}
	round := 0
	added := true
	for added {
		added = false
		for _, cKey := range creatorOrder {
			list := byCreator[cKey]
			if round < len(list) {
				mixed = append(mixed, list[round])
				added = true
			}
		}
		round++
	}
	return mixed
}

// ── SERVE IMAGE PROXY (/api/tikporn/image-proxy) ────────────────────────────

func (h *TikPornHandler) ServeImageProxy(w http.ResponseWriter, r *http.Request) {
	setCorsHeaders(w)
	if r.Method == "OPTIONS" {
		w.WriteHeader(http.StatusOK)
		return
	}

	rawURL := strings.TrimSpace(r.URL.Query().Get("url"))
	if rawURL == "" {
		http.Error(w, "missing url query parameter", http.StatusBadRequest)
		return
	}

	cacheKey := "img:" + rawURL
	if data := h.getFromCache(cacheKey); data != nil {
		w.Header().Set("Content-Type", detectImageContentType(rawURL))
		w.Header().Set("Cache-Control", "public, max-age=604800, immutable")
		w.Header().Set("X-Cache", "HIT")
		w.Write(data)
		return
	}

	headers := map[string]string{
		"User-Agent": tpUserAgent,
		"Referer":    "https://tik.porn/",
		"Accept":     "image/avif,image/webp,image/apng,image/svg+xml,image/*,*/*;q=0.8",
	}

	ctx, cancel := context.WithTimeout(r.Context(), 15*time.Second)
	defer cancel()

	data, code, err := h.client.FastGet(ctx, rawURL, headers, 15*1024*1024)
	if err != nil || code >= 400 || len(data) == 0 {
		http.Error(w, fmt.Sprintf("upstream returned %d", code), http.StatusBadGateway)
		return
	}

	h.setCache(cacheKey, data, 2*time.Hour)

	w.Header().Set("Content-Type", detectImageContentType(rawURL))
	w.Header().Set("Cache-Control", "public, max-age=604800, immutable")
	w.Write(data)
}

func detectImageContentType(rawURL string) string {
	lower := strings.ToLower(rawURL)
	if strings.Contains(lower, ".webp") {
		return "image/webp"
	}
	if strings.Contains(lower, ".png") {
		return "image/png"
	}
	if strings.Contains(lower, ".gif") {
		return "image/gif"
	}
	return "image/jpeg"
}

func parseISO8601Duration(d string) int {
	re := regexp.MustCompile(`PT(?:(\d+)H)?(?:(\d+)M)?(?:(\d+)S)?`)
	m := re.FindStringSubmatch(d)
	if len(m) == 4 {
		h, _ := strconv.Atoi(m[1])
		mins, _ := strconv.Atoi(m[2])
		s, _ := strconv.Atoi(m[3])
		return h*3600 + mins*60 + s
	}
	return 0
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

	ctx, cancel := context.WithTimeout(r.Context(), 25*time.Second)
	defer cancel()

	headers := map[string]string{
		"User-Agent": tpUserAgent,
		"Referer":    "https://tik.porn/",
		"Accept":     "text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8",
	}

	var modelsList []map[string]interface{}
	seenSlugs := make(map[string]bool)

	// 1. Fetch homepage to get live top models with verified avatars
	if homeBytes, code, hErr := h.client.FastGet(ctx, "https://tik.porn/", headers, 4*1024*1024); hErr == nil && code < 400 {
		scriptRe := regexp.MustCompile(`(?s)<script id="__NEXT_DATA__"[^>]*>(.*?)</script>`)
		if m := scriptRe.FindStringSubmatch(string(homeBytes)); len(m) >= 2 {
			var homeRoot map[string]interface{}
			if json.Unmarshal([]byte(m[1]), &homeRoot) == nil {
				if props, ok := homeRoot["props"].(map[string]interface{})["pageProps"].(map[string]interface{}); ok {
					if bestSlide, ok := props["homepageBestSlideData"].(map[string]interface{}); ok {
						if bestStars, ok := bestSlide["bestPornstars"].(map[string]interface{}); ok {
							if itemList, ok := bestStars["ItemList"].([]interface{}); ok && len(itemList) > 0 {
								if cWrap, ok := itemList[0].(map[string]interface{}); ok {
									if content, ok := cWrap["content"].([]interface{}); ok {
										for _, starItem := range content {
											if sMap, ok := starItem.(map[string]interface{}); ok {
												name, _ := sMap["name"].(string)
												link, _ := sMap["link"].(string)
												img, _ := sMap["image"].(string)
												slug := strings.TrimPrefix(link, "/")
												if slug != "" && !seenSlugs[slug] {
													seenSlugs[slug] = true
													if img == "" {
														if av, ok := tpVerifiedAvatars[slug]; ok {
															img = av
														} else {
															img = fmt.Sprintf("https://image-cdn.tik.porn/model/%s/avatar.jpg", slug)
														}
													}
													modelsList = append(modelsList, map[string]interface{}{
														"name":        name,
														"slug":        slug,
														"base_path":   link,
														"avatar_url":  img,
														"video_count": 40,
														"type":        "pornstar",
														"verified":    true,
													})
												}
											}
										}
									}
								}
							}
						}
					}
				}
			}
		}
	}

	// 2. Fetch full directory of models from https://tik.porn/models (286 models)
	if modelsHtml, code, mErr := h.client.FastGet(ctx, "https://tik.porn/models", headers, 4*1024*1024); mErr == nil && code < 400 {
		scriptRe := regexp.MustCompile(`(?s)<script id="__NEXT_DATA__"[^>]*>(.*?)</script>`)
		if m := scriptRe.FindStringSubmatch(string(modelsHtml)); len(m) >= 2 {
			var modelsRoot map[string]interface{}
			if json.Unmarshal([]byte(m[1]), &modelsRoot) == nil {
				if pageProps, ok := modelsRoot["props"].(map[string]interface{})["pageProps"].(map[string]interface{}); ok {
					if initList, ok := pageProps["initialListItems"].(map[string]interface{}); ok {
						if dataObj, ok := initList["data"].(map[string]interface{}); ok {
							if modelsRaw, ok := dataObj["models"].([]interface{}); ok {
								for _, mRaw := range modelsRaw {
									if mMap, ok := mRaw.(map[string]interface{}); ok {
										name, _ := mMap["name"].(string)
										basePath, _ := mMap["basePath"].(string)
										vCount, _ := mMap["videoCount"].(float64)
										mType, _ := mMap["type"].(string)
										slug := strings.TrimPrefix(basePath, "/")
										if slug == "" {
											slug = strings.ToLower(strings.ReplaceAll(name, " ", "-"))
										}
										if !seenSlugs[slug] && name != "" {
											seenSlugs[slug] = true
											avatar := ""
											if av, ok := tpVerifiedAvatars[slug]; ok {
												avatar = av
											} else {
												avatar = fmt.Sprintf("https://image-cdn.tik.porn/model/%s/avatar.jpg", slug)
											}
											modelsList = append(modelsList, map[string]interface{}{
												"name":        name,
												"slug":        slug,
												"base_path":   basePath,
												"avatar_url":  avatar,
												"video_count": int(vCount),
												"type":        mType,
												"verified":    true,
											})
										}
									}
								}
							}
						}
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

func (h *TikPornHandler) curatedModelsList(r *http.Request) []map[string]interface{} {
	names := []struct {
		name  string
		slug  string
		count int
	}{
		{"Reiraqx", "reiraqx", 40},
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
	}
	result := []map[string]interface{}{}
	for _, m := range names {
		av := fmt.Sprintf("https://image-cdn.tik.porn/model/%s/avatar.jpg", m.slug)
		if v, ok := tpVerifiedAvatars[m.slug]; ok {
			av = v
		}
		result = append(result, map[string]interface{}{
			"name":        m.name,
			"slug":        m.slug,
			"base_path":   "/" + m.slug,
			"avatar_url":  av,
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
			avatarURL = img
		} else {
			avatarURL = fmt.Sprintf("https://image-cdn.tik.porn/model/%s/avatar.jpg", slug)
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

	// Parse ALL creator videos from splitData (left + right) and videos.data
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

	// Also try fetching the HTML directly: https://tik.porn/{slug}
	profilePageURL := fmt.Sprintf("https://tik.porn/%s", slug)
	headers := map[string]string{
		"User-Agent": tpUserAgent,
		"Referer":    "https://tik.porn/",
		"Accept":     "text/html,application/xhtml+xml,application/json,*/*",
	}
	if htmlBytes, code, err := h.client.FastGet(ctx, profilePageURL, headers, 4*1024*1024); err == nil && code < 400 {
		scriptRe := regexp.MustCompile(`(?s)<script id="__NEXT_DATA__"[^>]*>(.*?)</script>`)
		if m := scriptRe.FindStringSubmatch(string(htmlBytes)); len(m) >= 2 {
			var root map[string]interface{}
			if json.Unmarshal([]byte(m[1]), &root) == nil {
				if props, ok := root["props"].(map[string]interface{})["pageProps"].(map[string]interface{}); ok {
					wrapper := map[string]interface{}{"pageProps": props}
					return json.Marshal(wrapper)
				}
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

	headers := map[string]string{
		"User-Agent": tpUserAgent,
		"Referer":    "https://tik.porn/",
		"Accept":     "text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8",
	}

	// 1. Fetch live trends from homepage SSR data (monthTopSearches & relatedSearches)
	if homeBytes, code, hErr := h.client.FastGet(ctx, "https://tik.porn/", headers, 4*1024*1024); hErr == nil && code < 400 {
		scriptRe := regexp.MustCompile(`(?s)<script id="__NEXT_DATA__"[^>]*>(.*?)</script>`)
		if m := scriptRe.FindStringSubmatch(string(homeBytes)); len(m) >= 2 {
			var homeRoot map[string]interface{}
			if json.Unmarshal([]byte(m[1]), &homeRoot) == nil {
				if props, ok := homeRoot["props"].(map[string]interface{})["pageProps"].(map[string]interface{}); ok {
					liveTrends := []string{}
					seenTerms := make(map[string]bool)

					addTerm := func(raw string) {
						clean := strings.TrimSpace(strings.TrimPrefix(raw, "#"))
						if len(clean) > 1 && !seenTerms[strings.ToLower(clean)] {
							seenTerms[strings.ToLower(clean)] = true
							liveTrends = append(liveTrends, clean)
						}
					}

					// monthTopSearches
					if trendData, ok := props["searchTrendData"].(map[string]interface{}); ok {
						if topList, ok := trendData["monthTopSearches"].([]interface{}); ok {
							for _, item := range topList {
								if iMap, ok := item.(map[string]interface{}); ok {
									if term, ok := iMap["term"].(string); ok {
										addTerm(term)
									}
								}
							}
						}
					}

					// relatedSearches
					if relList, ok := props["relatedSearches"].([]interface{}); ok {
						for _, item := range relList {
							if iMap, ok := item.(map[string]interface{}); ok {
								if term, ok := iMap["term"].(string); ok {
									addTerm(term)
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
	seenIDs := make(map[string]bool)

	pageProps, _ := root["pageProps"].(map[string]interface{})
	if pageProps == nil {
		return videos
	}

	addItems := func(rawList []interface{}) {
		for _, item := range rawList {
			if vMap, ok := item.(map[string]interface{}); ok {
				if v := h.formatVideoItem(req, vMap); v != nil {
					vid, _ := v["id"].(string)
					if vid != "" && !seenIDs[vid] {
						seenIDs[vid] = true
						videos = append(videos, v)
					}
				}
			}
		}
	}

	// 1. splitData.left.data & splitData.right.data (Rich direct MP4 videos!)
	if splitData, ok := pageProps["splitData"].(map[string]interface{}); ok {
		if left, ok := splitData["left"].(map[string]interface{}); ok {
			if lData, ok := left["data"].([]interface{}); ok {
				addItems(lData)
			}
		}
		if right, ok := splitData["right"].(map[string]interface{}); ok {
			if rData, ok := right["data"].([]interface{}); ok {
				addItems(rData)
			}
		}
	}

	// 2. initialResults.data (Search / Category results & nested videos)
	if initRes, ok := pageProps["initialResults"].(map[string]interface{}); ok {
		if data, ok := initRes["data"].([]interface{}); ok {
			for _, d := range data {
				if dMap, ok := d.(map[string]interface{}); ok {
					if _, hasVid := dMap["video_id"]; hasVid {
						addItems([]interface{}{dMap})
					} else if _, hasID := dMap["id"]; hasID && dMap["type"] != "ACTION" && dMap["type"] != "TAG" {
						addItems([]interface{}{dMap})
					}
					if vList, ok := dMap["videos"].([]interface{}); ok {
						gName, _ := dMap["name"].(string)
						gType, _ := dMap["type"].(string)
						gPath, _ := dMap["basePath"].(string)
						gImg, _ := dMap["image"].(string)
						var enriched []interface{}
						for _, sub := range vList {
							if sMap, ok := sub.(map[string]interface{}); ok {
								cp := make(map[string]interface{})
								for k, v := range sMap {
									cp[k] = v
								}
								if cp["title"] == nil || cp["title"] == "" {
									if gName != "" {
										cp["title"] = gName
									}
								}
								if gType == "CREATOR" || gType == "PORNSTAR" || gType == "USER" || gType == "MODEL" {
									if cp["creator_name"] == nil || cp["creator_name"] == "" {
										cp["creator_name"] = gName
										cp["creator_slug"] = strings.TrimPrefix(gPath, "/")
										cp["creator_avatar"] = gImg
									}
								} else if gName != "" {
									if cp["group_name"] == nil {
										cp["group_name"] = gName
									}
									if cp["creator_name"] == nil || cp["creator_name"] == "" {
										cp["creator_name"] = gName
										cp["creator_slug"] = strings.TrimPrefix(gPath, "/")
									}
								}
								enriched = append(enriched, cp)
							} else {
								enriched = append(enriched, sub)
							}
						}
						addItems(enriched)
					}
				}
			}
		}
	}

	// 3. initialVideoResults.data
	if initVid, ok := pageProps["initialVideoResults"].(map[string]interface{}); ok {
		if data, ok := initVid["data"].([]interface{}); ok {
			addItems(data)
		}
	}

	// 4. initialRelatedVideos.data
	if initRel, ok := pageProps["initialRelatedVideos"].(map[string]interface{}); ok {
		if data, ok := initRel["data"].([]interface{}); ok {
			addItems(data)
		}
	}

	// 5. firstVideo
	if firstV, ok := pageProps["firstVideo"].(map[string]interface{}); ok {
		addItems([]interface{}{firstV})
	}

	// 6. videos.data
	if vObj, ok := pageProps["videos"].(map[string]interface{}); ok {
		if vList, ok := vObj["data"].([]interface{}); ok {
			addItems(vList)
		}
	}

	// 7. initialListItems.data
	if initList, ok := pageProps["initialListItems"].(map[string]interface{}); ok {
		if data, ok := initList["data"].([]interface{}); ok {
			addItems(data)
		}
	}

	return videos
}

func (h *TikPornHandler) parseProfileVideos(req *http.Request, pageProps map[string]interface{}) []map[string]interface{} {
	videos := []map[string]interface{}{}
	seenIDs := make(map[string]bool)

	addItems := func(rawList []interface{}) {
		for _, item := range rawList {
			if vMap, ok := item.(map[string]interface{}); ok {
				if v := h.formatVideoItem(req, vMap); v != nil {
					vid, _ := v["id"].(string)
					if vid != "" && !seenIDs[vid] {
						seenIDs[vid] = true
						videos = append(videos, v)
					}
				}
			}
		}
	}

	// 1. splitData.left.data & splitData.right.data (HAS ALL 40-60+ CREATOR VIDEOS!)
	if splitData, ok := pageProps["splitData"].(map[string]interface{}); ok {
		if left, ok := splitData["left"].(map[string]interface{}); ok {
			if lData, ok := left["data"].([]interface{}); ok {
				addItems(lData)
			}
		}
		if right, ok := splitData["right"].(map[string]interface{}); ok {
			if rData, ok := right["data"].([]interface{}); ok {
				addItems(rData)
			}
		}
	}

	// 2. videos.data
	if vObj, ok := pageProps["videos"].(map[string]interface{}); ok {
		if vList, ok := vObj["data"].([]interface{}); ok {
			addItems(vList)
		}
	}

	// 3. initialProfileVideos.data
	if initProfile, ok := pageProps["initialProfileVideos"].(map[string]interface{}); ok {
		if data, ok := initProfile["data"].([]interface{}); ok {
			addItems(data)
		}
	}

	// 4. initialListItems.data
	if initList, ok := pageProps["initialListItems"].(map[string]interface{}); ok {
		if data, ok := initList["data"].([]interface{}); ok {
			addItems(data)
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

	title := ""
	if meta, ok := vMap["metadata"].(map[string]interface{}); ok {
		if t, ok := meta["title"].(string); ok && t != "" {
			title = t
		}
	}
	if title == "" {
		if t, ok := vMap["title"].(string); ok && t != "" {
			title = t
		}
	}
	if title == "" {
		if texts, ok := vMap["texts"].(map[string]interface{}); ok {
			if vTexts, ok := texts["video"].(map[string]interface{}); ok {
				if pt, ok := vTexts["parsed_text"].(string); ok && pt != "" {
					title = pt
				} else if t, ok := vTexts["text"].(string); ok && t != "" && !strings.Contains(t, "@{{") {
					title = t
				}
			}
			if title == "" {
				if prof, ok := texts["profile"].(map[string]interface{}); ok {
					if u, ok := prof["user"].(map[string]interface{}); ok {
						if d, ok := u["default"].(map[string]interface{}); ok {
							if t, ok := d["text"].(string); ok && t != "" {
								title = t
							}
						}
					}
				}
			}
		}
	}
	if title == "" {
		if act, ok := vMap["action"].(map[string]interface{}); ok {
			if n, ok := act["name"].(string); ok && n != "" {
				title = n
			}
		}
	}
	if title == "" {
		if prod, ok := vMap["producer"].(map[string]interface{}); ok {
			if n, ok := prod["name"].(string); ok && n != "" {
				title = n
			}
		}
	}
	if title == "" {
		if gn, ok := vMap["group_name"].(string); ok && gn != "" {
			title = gn
		}
	}
	if title == "" {
		title = fmt.Sprintf("Viral Reel #%s", videoID)
	}

	posterURL := ""
	for _, key := range []string{"poster", "poster_url", "thumbnail_url", "medium_thumb", "small_thumb", "image", "thumbnail", "preview"} {
		if p, ok := vMap[key].(string); ok && p != "" {
			posterURL = p
			break
		}
	}
	if posterURL == "" && len(videoID) >= 4 {
		prefix := videoID[:4]
		posterURL = fmt.Sprintf("https://image-cdn.tik.porn/video/%s/%s/poster.jpg?ver=2", prefix, videoID)
	}

	var directVideoURL string
	var directHlsURL string

	if srcObj, ok := vMap["source"].(map[string]interface{}); ok {
		if s, ok := srcObj["src"].(string); ok && s != "" {
			if strings.Contains(s, ".m3u8") {
				directHlsURL = s
			} else {
				directVideoURL = s
			}
		}
	}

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

	// We DO NOT skip items without direct stream! They are displayed in catalog,
	// and extracted on-the-fly when tapped / played!
	videoPageURL := fmt.Sprintf("https://tik.porn/video/%s", videoID)

	// Clean up title
	title = strings.TrimSpace(strings.ReplaceAll(title, " | Tik.Porn", ""))
	title = strings.TrimSpace(strings.ReplaceAll(title, "| Tik.Porn", ""))

	creatorName := "TikPorn Creator"
	creatorUsername := "tikporn"
	creatorSlug := ""
	creatorAvatar := ""

	// 1. Check "user" object (Solo & Amateur creators like reiraqx)
	if uMap, ok := vMap["user"].(map[string]interface{}); ok && uMap != nil {
		if n, ok := uMap["name"].(string); ok && n != "" {
			creatorName = n
			creatorUsername = strings.ToLower(strings.ReplaceAll(n, " ", "_"))
		}
		if s, ok := uMap["slug"].(string); ok && s != "" {
			creatorSlug = strings.TrimPrefix(s, "/")
		}
		if img, ok := uMap["image"].(string); ok && img != "" {
			creatorAvatar = img
		}
	}

	// 2. Check "creator" array
	if creatorName == "TikPorn Creator" || creatorAvatar == "" {
		if cList, ok := vMap["creator"].([]interface{}); ok && len(cList) > 0 {
			if cMap, ok := cList[0].(map[string]interface{}); ok {
				if n, ok := cMap["name"].(string); ok && n != "" && creatorName == "TikPorn Creator" {
					creatorName = n
					creatorUsername = strings.ToLower(strings.ReplaceAll(n, " ", "_"))
				}
				if s, ok := cMap["slug"].(string); ok && s != "" && creatorSlug == "" {
					creatorSlug = strings.TrimPrefix(s, "/")
				}
				if img, ok := cMap["image"].(string); ok && img != "" && creatorAvatar == "" {
					creatorAvatar = img
				}
			}
		}
	}

	// 3. Check "pornstars" array
	if creatorName == "TikPorn Creator" || creatorAvatar == "" {
		if pornstars, ok := vMap["pornstars"].([]interface{}); ok && len(pornstars) > 0 {
			if pMap, ok := pornstars[0].(map[string]interface{}); ok {
				if n, ok := pMap["name"].(string); ok && n != "" && creatorName == "TikPorn Creator" {
					creatorName = n
					creatorUsername = strings.ToLower(strings.ReplaceAll(n, " ", "_"))
				}
				if s, ok := pMap["slug"].(string); ok && s != "" && creatorSlug == "" {
					creatorSlug = strings.TrimPrefix(s, "/")
				}
				if img, ok := pMap["image"].(string); ok && img != "" && creatorAvatar == "" {
					creatorAvatar = img
				}
			}
		}
	}

	// 3b. Check "producer" object
	if creatorName == "TikPorn Creator" || creatorAvatar == "" {
		if prod, ok := vMap["producer"].(map[string]interface{}); ok && prod != nil {
			if n, ok := prod["name"].(string); ok && n != "" && creatorName == "TikPorn Creator" {
				creatorName = n
				creatorUsername = strings.ToLower(strings.ReplaceAll(n, " ", "_"))
			}
			if s, ok := prod["slug"].(string); ok && s != "" && creatorSlug == "" {
				creatorSlug = strings.TrimPrefix(s, "/")
			}
			if img, ok := prod["image"].(string); ok && img != "" && creatorAvatar == "" {
				creatorAvatar = img
			}
		}
	}

	// 3c. Check if title has "Creator : Action" structure
	if creatorName == "TikPorn Creator" && strings.Contains(title, ":") {
		parts := strings.Split(title, ":")
		cand := strings.TrimSpace(parts[0])
		if len(cand) >= 2 && len(cand) <= 30 {
			creatorName = cand
			creatorUsername = strings.ToLower(strings.ReplaceAll(cand, " ", "_"))
			if creatorSlug == "" {
				creatorSlug = creatorUsername
			}
		}
	}

	if creatorSlug == "" {
		for _, key := range []string{"creator_slug", "author_slug", "model_slug"} {
			if s, ok := vMap[key].(string); ok && s != "" {
				creatorSlug = strings.TrimPrefix(s, "/")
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

	// 4. Fallback to first word of title if valid name (e.g. "HelgaXO Sextoys" -> "HelgaXO")
	if creatorName == "TikPorn Creator" && title != "" {
		parts := strings.Fields(title)
		if len(parts) > 0 && len(parts[0]) >= 3 {
			firstWord := parts[0]
			lowerWord := strings.ToLower(firstWord)
			if lowerWord != "tikporn" && lowerWord != "video" && lowerWord != "sexy" && lowerWord != "hot" && lowerWord != "amateur" {
				creatorName = firstWord
				creatorUsername = lowerWord
				if creatorSlug == "" {
					creatorSlug = lowerWord
				}
			}
		}
	}

	// 5. Enrich avatar from verified map
	if creatorAvatar == "" && creatorSlug != "" {
		if av, ok := tpVerifiedAvatars[creatorSlug]; ok {
			creatorAvatar = av
		} else {
			creatorAvatar = fmt.Sprintf("https://image-cdn.tik.porn/model/%s/avatar.jpg", creatorSlug)
		}
	}

	duration := 0
	if d, ok := vMap["duration"].(float64); ok {
		duration = int(d)
	} else if meta, ok := vMap["metadata"].(map[string]interface{}); ok {
		if dStr, ok := meta["duration"].(string); ok && dStr != "" {
			duration = parseISO8601Duration(dStr)
		}
	}
	likes := 0
	if l, ok := vMap["likes"].(float64); ok {
		likes = int(l)
	}
	views := 0
	if v, ok := vMap["views"].(float64); ok {
		views = int(v)
	}

	return map[string]interface{}{
		"id":               videoID,
		"title":            title,
		"page_url":         videoPageURL,
		"video_url":        directVideoURL,
		"direct_video_url": directVideoURL,
		"hls_url":          directHlsURL,
		"direct_hls_url":   directHlsURL,
		"poster_url":       posterURL,
		"creator_name":     creatorName,
		"creator_username": creatorUsername,
		"creator_slug":     creatorSlug,
		"creator_avatar":   creatorAvatar,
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
