package sites

import (
	"context"
	"encoding/json"
	"fmt"
	"net/url"
	"regexp"
	"strconv"
	"strings"
	"time"
	"url-video-stream-server/internal/httpx"
	"url-video-stream-server/internal/models"
)

var (
	// Precompiled Pornhub regex patterns
	phViewKeyRe     = regexp.MustCompile(`(?:viewkey=|/video/)([a-zA-Z0-9]+)`)
	phTwitterRe     = regexp.MustCompile(`(?:name|property)=["']twitter:image(?:[:a-z]+)?["'][^>]+content=["']([^"']+)["']|content=["']([^"']+)["'][^>]+(?:name|property)=["']twitter:image(?:[:a-z]+)?["']`)
	phStaticRe      = regexp.MustCompile(`https://(?:ei|ci|di|fi|gi)\.phncdn\.com/videos/\d+/\d+/\d+/original/(?:\(m=[^\)]+\)\(mh=[^\)]+\))?\d+\.jpg`)
	phLinkRe        = regexp.MustCompile(`<link\s+[^>]*rel=["']image_src["'][^>]+href=["']([^"']+)["']|href=["']([^"']+)["'][^>]+rel=["']image_src["']`)
	phPosterRe      = regexp.MustCompile(`"poster_url"\s*:\s*"([^"]+)"`)
	phOGRe          = regexp.MustCompile(`property=["']og:image["'][^>]+content=["']([^"']+)["']|content=["']([^"']+)["'][^>]+property=["']og:image["']`)
	phHlsRe         = regexp.MustCompile(`https://(?:[a-z0-9-]+-h|[a-z0-9-]+-fl|ev-h|hv-h)\.phncdn\.com/hls/[^\s"'<>]+\.m3u8(?:\?[^\s"'<>]*)?`)
	phMp4Re         = regexp.MustCompile(`https://(?:[a-z0-9-]+-h|[a-z0-9-]+-fl|ev)\.phncdn\.com/[^\s"'<>]+\.mp4(?:\?[^\s"'<>]*)?`)
	phTitleRe       = regexp.MustCompile(`<title>([^<]+)</title>`)
	phTitleSuffixRe = regexp.MustCompile(`\s*[-–|]\s*Pornhub.*$`)
	phDigitRe       = regexp.MustCompile(`\d+`)
)

type PornhubExtractor struct{}

func NewPornhubExtractor() *PornhubExtractor {
	return &PornhubExtractor{}
}

func (e *PornhubExtractor) Name() string {
	return "pornhub"
}

func (e *PornhubExtractor) Domains() []string {
	return []string{"pornhub.com", "pornhub.org", "pornhubpremium.com", "phncdn.com"}
}

func (e *PornhubExtractor) IsMatch(rawURL string) bool {
	lower := strings.ToLower(rawURL)
	return strings.Contains(lower, "pornhub.com") ||
		strings.Contains(lower, "pornhub.org") ||
		strings.Contains(lower, "pornhubpremium.com") ||
		strings.Contains(lower, "phncdn.com")
}

func (e *PornhubExtractor) normalizeURL(rawURL string) string {
	clean := strings.TrimSpace(rawURL)
	for _, alias := range []string{"pornhub.org", "pornhubpremium.com"} {
		clean = strings.ReplaceAll(clean, alias, "pornhub.com")
	}
	clean = strings.Replace(clean, "://pornhub.com", "://www.pornhub.com", 1)
	return clean
}

func (e *PornhubExtractor) extractViewKey(rawURL string) string {
	if p, err := url.Parse(rawURL); err == nil {
		if vk := p.Query().Get("viewkey"); vk != "" {
			return vk
		}
	}
	if m := phViewKeyRe.FindStringSubmatch(rawURL); len(m) > 1 {
		return m[1]
	}
	return ""
}

// extractBalancedBlock extracts a JSON block with matched brackets/braces
func extractBalancedBlock(src string, startIdx int, openChar, closeChar byte) string {
	if startIdx < 0 || startIdx >= len(src) {
		return ""
	}
	firstOpen := strings.IndexByte(src[startIdx:], openChar)
	if firstOpen == -1 {
		return ""
	}
	start := startIdx + firstOpen
	depth := 0
	inString := false
	escape := false

	for i := start; i < len(src); i++ {
		ch := src[i]
		if escape {
			escape = false
			continue
		}
		if ch == '\\' {
			escape = true
			continue
		}
		if ch == '"' {
			inString = !inString
			continue
		}
		if !inString {
			if ch == openChar {
				depth++
			} else if ch == closeChar {
				depth--
				if depth == 0 {
					return src[start : i+1]
				}
			}
		}
	}
	return ""
}

// Extract executes a parallel scrape through Cloudflare Edge Worker and direct connection
func (e *PornhubExtractor) Extract(ctx context.Context, rawURL string) (*models.ExtractResponse, error) {
	viewKey := e.extractViewKey(rawURL)
	targetURL := e.normalizeURL(rawURL)

	type scrapeRes struct {
		resp *models.ExtractResponse
		err  error
	}

	resChan := make(chan scrapeRes, 2)
	raceCtx, cancel := context.WithTimeout(ctx, 7*time.Second)
	defer cancel()

	// Candidate 1: HTML Scrape through Cloudflare Edge Worker & Direct parallel race
	go func() {
		workerURL := CFWorkerProxyBase +
			url.QueryEscape(targetURL) +
			"&referer=" + url.QueryEscape("https://www.pornhub.com/")

		candidates := []httpx.CandidateRequest{
			{
				URL: workerURL,
				Headers: map[string]string{
					"User-Agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36",
					"Referer":    "https://www.pornhub.com/",
				},
			},
			{
				URL: targetURL,
				Headers: map[string]string{
					"User-Agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36",
					"Referer":    "https://www.pornhub.com/",
					"Cookie":     "platform=pc; ageVerified=1; hasVisited=1; age_verified=1; disclaimer=1; accessAgeDisclaimerPH=1; RTA=1; IS_MOBILE=0",
				},
			},
		}

		winner, err := httpx.DefaultClient.RaceFetch(raceCtx, candidates, func(status int, b []byte) bool {
			return status == 200 && len(b) > 4000
		})
		if err != nil || winner == nil {
			resChan <- scrapeRes{err: fmt.Errorf("html fetch failed: %v", err)}
			return
		}

		html := string(winner.Body)
		cleanHTML := strings.ReplaceAll(html, `\/`, `/`)
		title, thumb, duration, streamURL, format, qualities := e.scrapeFromHTML(html, cleanHTML)

		if streamURL != "" {
			resChan <- scrapeRes{
				resp: buildPHResponse(title, thumb, duration, streamURL, format, qualities, rawURL),
			}
			return
		}
		resChan <- scrapeRes{err: fmt.Errorf("no valid stream in html")}
	}()

	// Candidate 2: Webmasters API for Title/Thumb fallback metadata
	if viewKey != "" {
		go func() {
			apiURL := "https://www.pornhub.com/webmasters/video_by_id?id=" + viewKey
			workerAPIURL := CFWorkerProxyBase + url.QueryEscape(apiURL) + "&referer=" + url.QueryEscape("https://www.pornhub.com/")
			headers := map[string]string{
				"User-Agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36",
				"Cookie":     "platform=pc; age_verified=1; ageVerified=1",
			}
			body, code, err := httpx.DefaultClient.FastGet(raceCtx, workerAPIURL, headers, 128*1024)
			if err == nil && code == 200 {
				var apiResp struct {
					Video struct {
						Title            string        `json:"title"`
						Duration         string        `json:"duration"`
						Thumbs           []struct{ URL string `json:"url"` } `json:"thumbs"`
						MediaDefinitions []mediaDefAPI `json:"mediaDefinitions"`
					} `json:"video"`
				}
				if jsonErr := json.Unmarshal(body, &apiResp); jsonErr == nil && len(apiResp.Video.MediaDefinitions) > 0 {
					thumb := ""
					if len(apiResp.Video.Thumbs) > 0 {
						thumb = apiResp.Video.Thumbs[len(apiResp.Video.Thumbs)-1].URL
					}
					streamURL, format, qualities := pickBestStream(apiResp.Video.MediaDefinitions)
					if streamURL != "" {
						resChan <- scrapeRes{
							resp: buildPHResponse(apiResp.Video.Title, thumb, apiResp.Video.Duration, streamURL, format, qualities, rawURL),
						}
						return
					}
				}
			}
			resChan <- scrapeRes{err: fmt.Errorf("api stream not available")}
		}()
	}

	var lastErr error
	for i := 0; i < 2; i++ {
		select {
		case r := <-resChan:
			if r.resp != nil && r.resp.Success {
				cancel()
				return r.resp, nil
			}
			if r.err != nil {
				lastErr = r.err
			}
		case <-raceCtx.Done():
			return nil, fmt.Errorf("pornhub extraction timed out")
		}
	}

	if lastErr != nil {
		return nil, lastErr
	}
	return nil, fmt.Errorf("failed to extract stream from pornhub")
}

func extractPermanentThumb(cleanBody string) string {
	// 1. Prioritize Twitter Card image
	if m := phTwitterRe.FindStringSubmatch(cleanBody); len(m) > 0 {
		if m[1] != "" {
			return sanitizeCodec(m[1])
		}
		if len(m) > 2 && m[2] != "" {
			return sanitizeCodec(m[2])
		}
	}

	// 2. Look for permanent static CDN original thumbnail
	if m := phStaticRe.FindString(cleanBody); m != "" {
		return sanitizeCodec(m)
	}

	// 3. Look for link[rel="image_src"]
	if m := phLinkRe.FindStringSubmatch(cleanBody); len(m) > 0 {
		if m[1] != "" {
			return sanitizeCodec(m[1])
		}
		if len(m) > 2 && m[2] != "" {
			return sanitizeCodec(m[2])
		}
	}

	// 4. Look for poster_url in JSON / flashvars
	if m := phPosterRe.FindStringSubmatch(cleanBody); len(m) > 1 {
		return sanitizeCodec(m[1])
	}

	// 5. Fallback to OpenGraph og:image
	if m := phOGRe.FindStringSubmatch(cleanBody); len(m) > 0 {
		if m[1] != "" {
			return sanitizeCodec(m[1])
		}
		if len(m) > 2 && m[2] != "" {
			return sanitizeCodec(m[2])
		}
	}

	return ""
}

func (e *PornhubExtractor) scrapeFromHTML(body, cleanBody string) (title, thumb, duration, streamURL, format string, qualities map[string]string) {
	qualities = make(map[string]string)
	format = "m3u8"

	// Extract permanent thumbnail (100-year validity)
	thumb = extractPermanentThumb(cleanBody)

	// 1. Scan all flashvars_ blocks with balanced braces
	pos := 0
	for {
		idx := strings.Index(cleanBody[pos:], "flashvars_")
		if idx == -1 {
			break
		}
		actualIdx := pos + idx
		eqIdx := strings.Index(cleanBody[actualIdx:], "=")
		if eqIdx != -1 && eqIdx < 40 {
			block := extractBalancedBlock(cleanBody, actualIdx+eqIdx, '{', '}')
			if block != "" {
				var fv map[string]interface{}
				if err := json.Unmarshal([]byte(block), &fv); err == nil {
					if t, ok := fv["video_title"].(string); ok && t != "" && title == "" {
						title = t
					}
					if thumb == "" {
						if p, ok := fv["poster_url"].(string); ok && p != "" {
							thumb = p
						} else if img, ok := fv["image_url"].(string); ok && img != "" {
							thumb = img
						}
					}
					if d, ok := fv["video_duration"].(float64); ok && duration == "" {
						duration = strconv.Itoa(int(d))
					} else if d, ok := fv["video_duration"].(string); ok && duration == "" {
						duration = d
					}

					var rawDefs []interface{}
					if md, ok := fv["mediaDefinitions"].([]interface{}); ok {
						rawDefs = md
					} else if md, ok := fv["mediaDefinition"].([]interface{}); ok {
						rawDefs = md
					}
					if len(rawDefs) > 0 {
						sURL, fmtStr, qMap := pickBestStreamRaw(rawDefs)
						if sURL != "" {
							streamURL = sURL
							format = fmtStr
							for k, v := range qMap {
								qualities[k] = v
							}
							break
						}
					}
				}
			}
		}
		pos = actualIdx + 10
	}

	// 2. Scan all mediaDefinitions / mediaDefinition JSON arrays in HTML directly
	if streamURL == "" {
		for _, key := range []string{`"mediaDefinitions":`, `"mediaDefinition":`} {
			searchPos := 0
			for {
				idx := strings.Index(cleanBody[searchPos:], key)
				if idx == -1 {
					break
				}
				actualIdx := searchPos + idx + len(key)
				arrStr := extractBalancedBlock(cleanBody, actualIdx, '[', ']')
				if arrStr != "" {
					var rawDefs []interface{}
					if jsonErr := json.Unmarshal([]byte(arrStr), &rawDefs); jsonErr == nil && len(rawDefs) > 0 {
						sURL, fmtStr, qMap := pickBestStreamRaw(rawDefs)
						if sURL != "" {
							streamURL = sURL
							format = fmtStr
							for k, v := range qMap {
								qualities[k] = v
							}
							break
						}
					}
					searchPos = actualIdx + len(arrStr)
				} else {
					searchPos = actualIdx + 1
				}
			}
			if streamURL != "" {
				break
			}
		}
	}

	// 3. Fallbacks for HLS master playlist URL in HTML
	if streamURL == "" {
		if m := phHlsRe.FindString(cleanBody); m != "" {
			streamURL = sanitizeCodec(m)
			format = "m3u8"
		}
	}

	// 4. Fallback for direct MP4
	if streamURL == "" {
		if m := phMp4Re.FindString(cleanBody); m != "" && !strings.Contains(m, "/plain/") && !strings.Contains(m, "pix-") {
			streamURL = sanitizeCodec(m)
			format = "mp4"
		}
	}

	if title == "" {
		if m := phTitleRe.FindStringSubmatch(body); len(m) > 1 {
			title = strings.TrimSpace(phTitleSuffixRe.ReplaceAllString(m[1], ""))
		}
	}

	title = strings.TrimSpace(title)
	thumb = sanitizeCodec(thumb)
	streamURL = sanitizeCodec(streamURL)
	return
}

type mediaDefAPI struct {
	VideoURL string      `json:"videoUrl"`
	Format   string      `json:"format"`
	Quality  interface{} `json:"quality"`
}

func sanitizeCodec(raw string) string {
	raw = strings.ReplaceAll(raw, `\/`, `/`)
	raw = strings.ReplaceAll(raw, `&amp;`, `&`)
	raw = strings.ReplaceAll(raw, `&amp%3B`, `&`)
	raw = strings.ReplaceAll(raw, `&amp%3b`, `&`)
	raw = strings.ReplaceAll(raw, `\u0026amp;`, `&`)
	raw = strings.ReplaceAll(raw, `\u0026`, `&`)
	raw = strings.ReplaceAll(raw, ".av1.", ".h264.")
	raw = strings.ReplaceAll(raw, "hv-h.phncdn.com", "ev-h.phncdn.com")
	raw = strings.ReplaceAll(raw, "://hv-", "://ev-")
	return raw
}

func pickBestStream(defs []mediaDefAPI) (streamURL, format string, qualities map[string]string) {
	qualities = make(map[string]string)
	var bestHLS, bestMP4 string
	maxHLSQ := 0
	maxMP4Q := 0

	// 1. Scan and collect all valid HLS streams (Primary full-featured streaming)
	for _, md := range defs {
		vURL := sanitizeCodec(md.VideoURL)
		if vURL == "" || strings.Contains(vURL, "get_media") || strings.Contains(vURL, "/plain/") {
			continue
		}
		qStr, qNum := parseQuality(md.Quality)
		if qStr != "" {
			qualities[qStr] = vURL
		}

		if md.Format == "hls" || strings.Contains(vURL, ".m3u8") {
			if qNum > maxHLSQ || bestHLS == "" {
				maxHLSQ = qNum
				bestHLS = vURL
			}
		} else if md.Format == "mp4" || strings.Contains(vURL, ".mp4") {
			if qNum > maxMP4Q || bestMP4 == "" {
				maxMP4Q = qNum
				bestMP4 = vURL
			}
		}
	}

	// Prefer 720p or 480p over heavy 1080p to prevent mobile client buffering timeouts
	if q, ok := qualities["720p"]; ok && q != "" {
		return q, "m3u8", qualities
	}
	if q, ok := qualities["480p"]; ok && q != "" {
		return q, "m3u8", qualities
	}
	if bestHLS != "" {
		return bestHLS, "m3u8", qualities
	}
	if bestMP4 != "" {
		return bestMP4, "mp4", qualities
	}
	return "", "m3u8", qualities
}

func pickBestStreamRaw(defs []interface{}) (streamURL, format string, qualities map[string]string) {
	qualities = make(map[string]string)
	var bestHLS, bestMP4 string
	maxHLSQ := 0
	maxMP4Q := 0

	for _, item := range defs {
		m, ok := item.(map[string]interface{})
		if !ok {
			continue
		}
		vURL, _ := m["videoUrl"].(string)
		vURL = sanitizeCodec(vURL)
		if vURL == "" || strings.Contains(vURL, "get_media") || strings.Contains(vURL, "/plain/") {
			continue
		}

		fmtStr, _ := m["format"].(string)
		qStr, qNum := parseQuality(m["quality"])
		if qStr != "" {
			qualities[qStr] = vURL
		}

		if fmtStr == "hls" || strings.Contains(vURL, ".m3u8") {
			if qNum > maxHLSQ || bestHLS == "" {
				maxHLSQ = qNum
				bestHLS = vURL
			}
		} else if fmtStr == "mp4" || strings.Contains(vURL, ".mp4") {
			if qNum > maxMP4Q || bestMP4 == "" {
				maxMP4Q = qNum
				bestMP4 = vURL
			}
		}
	}

	// Prefer 720p or 480p over heavy 1080p to prevent mobile client buffering timeouts
	if q, ok := qualities["720p"]; ok && q != "" {
		return q, "m3u8", qualities
	}
	if q, ok := qualities["480p"]; ok && q != "" {
		return q, "m3u8", qualities
	}
	if bestHLS != "" {
		return bestHLS, "m3u8", qualities
	}
	if bestMP4 != "" {
		return bestMP4, "mp4", qualities
	}
	return "", "m3u8", qualities
}

func parseQuality(q interface{}) (qStr string, qNum int) {
	switch v := q.(type) {
	case string:
		qStr = v
		if n, err := strconv.Atoi(phDigitRe.FindString(v)); err == nil {
			qNum = n
		}
	case float64:
		qNum = int(v)
		qStr = fmt.Sprintf("%dp", qNum)
	case int:
		qNum = v
		qStr = fmt.Sprintf("%dp", qNum)
	case []interface{}:
		if len(v) > 0 {
			qStr = fmt.Sprintf("%v", v[0])
			if n, err := strconv.Atoi(phDigitRe.FindString(qStr)); err == nil {
				qNum = n
			}
		}
	}
	if qStr != "" && !strings.HasSuffix(qStr, "p") && qNum > 0 {
		qStr = fmt.Sprintf("%dp", qNum)
	}
	return
}

const phCFWorkerBase = CFWorkerProxyBase

func wrapPHWorkerURL(targetURL string) string {
	if targetURL == "" {
		return ""
	}
	if strings.Contains(targetURL, "workers.dev") {
		return targetURL
	}
	return phCFWorkerBase + url.QueryEscape(targetURL) + "&referer=" + url.QueryEscape("https://www.pornhub.com/")
}

func buildPHResponse(title, thumb, duration, streamURL, format string, qualities map[string]string, originalURL string) *models.ExtractResponse {
	streamURL = sanitizeCodec(streamURL)
	playableURL := streamURL
	if strings.Contains(streamURL, "phncdn.com") || strings.Contains(streamURL, "pornhub.com") {
		playableURL = wrapPHWorkerURL(streamURL)
	}

	proxiedQualities := make(map[string]string)
	for k, v := range qualities {
		cleaned := sanitizeCodec(v)
		if strings.Contains(cleaned, "phncdn.com") || strings.Contains(cleaned, "pornhub.com") {
			proxiedQualities[k] = wrapPHWorkerURL(cleaned)
		} else {
			proxiedQualities[k] = cleaned
		}
	}

	proxiedThumb := thumb
	if strings.Contains(thumb, "phncdn.com") || strings.Contains(thumb, "pornhub.com") {
		proxiedThumb = wrapPHWorkerURL(thumb)
	}

	return &models.ExtractResponse{
		Success:      true,
		OriginalURL:  originalURL,
		PlayableURL:  playableURL,
		Format:       format,
		Title:        title,
		ThumbnailURL: proxiedThumb,
		Duration:     duration,
		Qualities:    proxiedQualities,
		Category:     "18+ / Adult",
		Headers: map[string]string{
			"Referer": "https://www.pornhub.com/",
			"Origin":  "https://www.pornhub.com",
			"Cookie":  "platform=pc; ageVerified=1; age_verified=1; disclaimer=1; IS_MOBILE=0",
		},
		NeedsProxy: false,
		Message:    "Pornhub stream extracted in hyper-speed 🚀",
	}
}
