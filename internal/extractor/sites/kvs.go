package sites

import (
	"context"
	"fmt"
	"html"
	"net/http"
	"net/url"
	"regexp"
	"strconv"
	"strings"
	"time"
	"url-video-stream-server/internal/httpx"
	"url-video-stream-server/internal/models"
)

var (
	// Precompiled KVS title patterns
	kvsTitlePatterns = []*regexp.Regexp{
		regexp.MustCompile(`video_title\s*:\s*['"]((?:[^'"\\]|\\.)+)['"]`),
		regexp.MustCompile(`video_title\s*=\s*['"]((?:[^'"\\]|\\.)+)['"]`),
		regexp.MustCompile(`property="og:title"\s+content="([^"]+)"`),
		regexp.MustCompile(`content="([^"]+)"\s+property="og:title"`),
		regexp.MustCompile(`name="twitter:title"\s+content="([^"]+)"`),
		regexp.MustCompile(`<h1[^>]*class="[^"]*title[^"]*"[^>]*>(.*?)</h1>`),
		regexp.MustCompile(`<h1[^>]*>(.*?)</h1>`),
		regexp.MustCompile(`document\.title\s*=\s*['"]([^'"]+)['"]`),
		regexp.MustCompile(`<title[^>]*>(.*?)</title>`),
	}

	// Precompiled KVS thumbnail patterns
	kvsThumbPatterns = []*regexp.Regexp{
		regexp.MustCompile(`flashvars\s*\[\s*['"]preview_url['"]\s*\]\s*=\s*['"]([^'"]+)['"]`),
		regexp.MustCompile(`flashvars\.preview_url\s*=\s*['"]([^'"]+)['"]`),
		regexp.MustCompile(`preview_url\s*[:=]\s*['"]([^'"]+)['"]`),
		regexp.MustCompile(`screen_url\s*[:=]\s*['"]([^'"]+)['"]`),
		regexp.MustCompile(`screenshot_url\s*[:=]\s*['"]([^'"]+)['"]`),
		regexp.MustCompile(`poster\s*[:=]\s*['"]([^'"]+)['"]`),
		regexp.MustCompile(`video_poster\s*[:=]\s*['"]([^'"]+)['"]`),
		regexp.MustCompile(`thumbnail_url\s*[:=]\s*['"]([^'"]+)['"]`),
		regexp.MustCompile(`(?:property|name)=['"](?:og:image|twitter:image|thumbnailUrl|image)['"]\s+content=['"]([^'"]+)['"]`),
		regexp.MustCompile(`content=['"]([^'"]+)['"]\s+(?:property|name)=['"](?:og:image|twitter:image|thumbnailUrl|image)['"]`),
		regexp.MustCompile(`<link\s+[^>]*rel=['"](?:image_src|thumbnail)['"][^>]*href=['"]([^'"]+)['"]`),
		regexp.MustCompile(`<meta\s+[^>]*itemprop=['"]thumbnailUrl['"][^>]*content=['"]([^'"]+)['"]`),
		regexp.MustCompile(`(?:data-poster|data-preview|data-thumb)=['"]([^'"]+\.(?:jpg|jpeg|png|webp)[^'"]*)['"]`),
		regexp.MustCompile(`class="[^"]*player-poster[^"]*"[^>]+src="([^"]+)"`),
	}

	// Precompiled helpers for clean Title & Thumb
	kvsHtmlTagRe     = regexp.MustCompile(`<[^>]*>`)
	kvsBrandSuffixRe = regexp.MustCompile(`\s*[-–|]\s*(?:YouX|TXXX|PornOne|Tube8|Hclips|Hotmovs|DrTuber|KVS).*$`)
	kvsScreenRe      = regexp.MustCompile(`https?://[^"'\s<>]+\.(?:jpg|webp|jpeg|png)(?:\?[^"'\s<>]*)?`)
	kvsRelScreenRe   = regexp.MustCompile(`(?:/contents/videos_screenshots/[^"'\s<>]+\.(?:jpg|webp|jpeg|png)(?:\?[^"'\s<>]*)?)`)
	kvsMainVidRe     = regexp.MustCompile(`(?:video_url|video_url_hq|file|src)\s*:\s*['"]([^'"]+\.(?:mp4|m3u8)[^'"]*)['"]`)
	kvsMainTextRe    = regexp.MustCompile(`video_url_text\s*:\s*['"]([^'"]+)['"]`)
	kvsSourcesRe     = regexp.MustCompile(`['"]?(?:file|src)['"]?\s*:\s*['"]([^'"]+\.(?:mp4|m3u8)[^'"]*)['"]`)
	kvsSourceTagRe   = regexp.MustCompile(`<(?:video|source)[^>]+(?:src|data-src)=["']([^"']+\.(?:mp4|m3u8)[^"']*)["']`)
	kvsMetaContentRe = regexp.MustCompile(`(?:itemprop=["']contentUrl["']\s+content=["']([^"']+)["']|content=["']([^"']+)["']\s+itemprop=["']contentUrl["']|property=["']og:video(?::url)?["']\s+content=["']([^"']+)["'])`)

	kvsAltUrlRes = []*regexp.Regexp{
		regexp.MustCompile(`video_alt_url\s*:\s*['"]([^'"]+)['"]`),
		regexp.MustCompile(`video_alt_url2\s*:\s*['"]([^'"]+)['"]`),
		regexp.MustCompile(`video_alt_url3\s*:\s*['"]([^'"]+)['"]`),
		regexp.MustCompile(`video_alt_url4\s*:\s*['"]([^'"]+)['"]`),
		regexp.MustCompile(`video_alt_url5\s*:\s*['"]([^'"]+)['"]`),
	}
	kvsAltTextRes = []*regexp.Regexp{
		regexp.MustCompile(`video_alt_url_text\s*:\s*['"]([^'"]+)['"]`),
		regexp.MustCompile(`video_alt_url2_text\s*:\s*['"]([^'"]+)['"]`),
		regexp.MustCompile(`video_alt_url3_text\s*:\s*['"]([^'"]+)['"]`),
		regexp.MustCompile(`video_alt_url4_text\s*:\s*['"]([^'"]+)['"]`),
		regexp.MustCompile(`video_alt_url5_text\s*:\s*['"]([^'"]+)['"]`),
	}

	kvsVideoNumRe  = regexp.MustCompile(`^video\d+$`)
	kvsExtRe       = regexp.MustCompile(`\.(?:html|php|mp4)$`)
	kvsDelimRe     = regexp.MustCompile(`[-_+]+`)
)

type KVSExtractor struct{}

func NewKVSExtractor() *KVSExtractor {
	return &KVSExtractor{}
}

func (e *KVSExtractor) Name() string {
	return "kvs"
}

func (e *KVSExtractor) Domains() []string {
	return []string{
		"youx.xxx",
		"youx.com",
		"youx.tube",
		"youx.tv",
		"youx",
		"txxx.com",
		"txxx.tube",
		"txxx",
		"pornone.com",
		"tube8.com",
		"hclips.com",
		"hotmovs.com",
		"drtuber.com",
		"desitales2.com",
		"desitales.com",
		"kamareels2.com",
		"kamareels.com",
		"fapnado.com",
		"xvideos.party",
		"indiansexstories.net",
		"bhabhixxx.net",
		"pimpbunny.com",
		"pimpbunny",
	}
}

func (e *KVSExtractor) IsMatch(rawURL string) bool {
	lower := strings.ToLower(rawURL)
	for _, d := range e.Domains() {
		if strings.Contains(lower, d) {
			return true
		}
	}
	return false
}

func (e *KVSExtractor) Extract(ctx context.Context, rawURL string) (*models.ExtractResponse, error) {
	parsed, err := url.Parse(rawURL)
	if err != nil {
		return nil, fmt.Errorf("invalid URL: %v", err)
	}

	headers := map[string]string{
		"User-Agent":      "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36",
		"Accept":          "text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8",
		"Accept-Language": "en-US,en;q=0.9",
		"Referer":         rawURL,
	}

	bodyBytes, code, err := fetchKVSPage(ctx, rawURL, headers)
	if err != nil || code >= 400 {
		return nil, fmt.Errorf("failed to fetch KVS page: %v (code: %d)", err, code)
	}
	body := string(bodyBytes)

	cleanBody := strings.ReplaceAll(body, `\/`, `/`)

	// 1. Comprehensive Title Extraction with Slug Fallback
	title := ""
	for _, p := range kvsTitlePatterns {
		if m := p.FindStringSubmatch(cleanBody); len(m) > 1 {
			cand := strings.TrimSpace(html.UnescapeString(m[1]))
			// Unescape JS string escapes left over from flashvars (e.g. Gattouz0\'s).
			cand = strings.ReplaceAll(cand, `\'`, `'`)
			cand = strings.ReplaceAll(cand, `\"`, `"`)
			cand = kvsHtmlTagRe.ReplaceAllString(cand, "")
			cand = kvsBrandSuffixRe.ReplaceAllString(cand, "")
			cand = strings.TrimSpace(cand)
			if cand != "" && !strings.Contains(strings.ToLower(cand), "404") &&
				!strings.Contains(strings.ToLower(cand), "access denied") &&
				!strings.Contains(strings.ToLower(cand), "attention required") {
				title = cand
				break
			}
		}
	}
	if title == "" || title == parsed.Host {
		slugTitle := extractTitleFromSlug(rawURL)
		if slugTitle != "" {
			title = slugTitle
		} else {
			title = parsed.Host
		}
	}

	// 2. Comprehensive High-Res Thumbnail Extraction for KVS & YouX
	thumb := ""
	for _, p := range kvsThumbPatterns {
		if m := p.FindStringSubmatch(cleanBody); len(m) > 1 {
			cand := cleanKvsUrl(m[1], parsed)
			if cand != "" && !strings.HasSuffix(cand, ".mp4") && !strings.Contains(cand, "blank.gif") {
				thumb = cand
				break
			}
		}
	}
	if thumb == "" {
		// Match any screenshot or preview pattern in page body
		for _, m := range kvsScreenRe.FindAllString(cleanBody, 30) {
			if strings.Contains(m, "videos_screenshots") || strings.Contains(m, "preview") || strings.Contains(m, "screenshot") || strings.Contains(m, "thumb") || strings.Contains(m, "poster") {
				if !strings.Contains(m, "avatar") && !strings.Contains(m, "icon") && !strings.Contains(m, "blank") {
					thumb = m
					break
				}
			}
		}
	}
	if thumb == "" {
		if m := kvsRelScreenRe.FindString(cleanBody); m != "" {
			thumb = cleanKvsUrl(m, parsed)
		}
	}
	thumb = cleanKvsUrl(thumb, parsed)

	// 3. Video Stream URLs & Qualities Extraction
	qualities := make(map[string]string)
	streamURL := ""

	// Check flashvars / player config video_url
	if m := kvsMainVidRe.FindStringSubmatch(cleanBody); len(m) > 1 {
		cand := cleanKvsUrl(m[1], parsed)
		if cand != "" && !strings.HasSuffix(cand, ".jpg") && !strings.Contains(cand, "trailer") {
			streamURL = cand
			qualities[kvsStreamLabel(cand, cleanBody)] = cand
		}
	}

	// Check JSON sources: [{file: "...", label: "720p"}, ...]
	for _, m := range kvsSourcesRe.FindAllStringSubmatch(cleanBody, 10) {
		cand := cleanKvsUrl(m[1], parsed)
		if cand != "" && !strings.HasSuffix(cand, ".jpg") && !strings.Contains(cand, "trailer") {
			if streamURL == "" {
				streamURL = cand
			}
			if strings.Contains(cand, "1080") {
				qualities["1080p Full HD"] = cand
			} else if strings.Contains(cand, "720") {
				qualities["720p HD"] = cand
			} else if strings.Contains(cand, "480") {
				qualities["480p SD"] = cand
			} else if strings.Contains(cand, "360") {
				qualities["360p Low"] = cand
			}
		}
	}

	// Check alternate qualities: video_alt_url, video_alt_url2, etc.
	for i := 0; i < len(kvsAltUrlRes); i++ {
		altRe := kvsAltUrlRes[i]
		if m := altRe.FindStringSubmatch(cleanBody); len(m) > 1 {
			altUrl := cleanKvsUrl(m[1], parsed)
			if altUrl != "" && !strings.HasSuffix(altUrl, ".jpg") {
				label := fmt.Sprintf("Quality %d", i+1)
				textRe := kvsAltTextRes[i]
				if tm := textRe.FindStringSubmatch(cleanBody); len(tm) > 1 && strings.TrimSpace(tm[1]) != "" {
					label = strings.TrimSpace(tm[1])
				}
				qualities[label] = altUrl
				if streamURL == "" {
					streamURL = altUrl
				}
			}
		}
	}

	// Check HTML5 video / source tags if no flashvars stream found
	if streamURL == "" {
		for _, m := range kvsSourceTagRe.FindAllStringSubmatch(cleanBody, 5) {
			cand := cleanKvsUrl(m[1], parsed)
			if cand != "" && !strings.Contains(cand, "/ads/") && !strings.Contains(cand, "trailer") {
				streamURL = cand
				break
			}
		}
	}

	// Fallback to meta contentUrl or og:video
	if streamURL == "" {
		if m := kvsMetaContentRe.FindStringSubmatch(cleanBody); len(m) > 1 {
			for idx := 1; idx < len(m); idx++ {
				if m[idx] != "" {
					cand := cleanKvsUrl(m[idx], parsed)
					if cand != "" && !strings.HasSuffix(cand, ".jpg") {
						streamURL = cand
						break
					}
				}
			}
		}
	}

	// Prefer the highest resolution available for the playable URL.
	// `video_url` is the base (usually lowest) rendition while `video_alt_url*`
	// carry the higher ones, so the first match is almost never the best one.
	if best := bestKvsQuality(qualities); best != "" {
		streamURL = best
	}

	if streamURL == "" {
		return nil, fmt.Errorf("no valid KVS/YouX video stream found")
	}

	format := "mp4"
	if strings.Contains(strings.ToLower(streamURL), ".m3u8") {
		format = "m3u8"
	}

	reqHeaders := map[string]string{
		// KVS CDNs (e.g. PimpBunny) reject a Referer pointing at the watch page
		// itself with HTTP 403. The site root is accepted everywhere.
		"Referer":    fmt.Sprintf("%s://%s/", parsed.Scheme, parsed.Host),
		"Origin":     fmt.Sprintf("%s://%s", parsed.Scheme, parsed.Host),
		"User-Agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36",
	}

	return &models.ExtractResponse{
		Success:      true,
		OriginalURL:  rawURL,
		PlayableURL:  streamURL,
		Format:       format,
		Title:        title,
		ThumbnailURL: thumb,
		Category:     "18+ / Adult",
		Qualities:    qualities,
		Headers:      reqHeaders,
		Message:      "Extracted via High-Speed Lightning Engine ⚡",
	}, nil
}

// kvsFetchAttempts is how many times the watch page is requested before the
// extractor gives up. PimpBunny's origin intermittently answers with 403/429 or
// stalls for tens of seconds, and a single failed fetch previously made the
// whole extraction look like a dead stream.
const kvsFetchAttempts = 3

// fetchKVSPage downloads a KVS watch page with retries.
//
// The shared DefaultClient has a 10s request budget, but heavily loaded KVS
// origins (PimpBunny in particular) routinely take longer than that to render a
// watch page. The unbounded streaming client is used instead, bounded by the
// caller's context, so a slow page is never silently converted into a
// "no stream found" failure.
func fetchKVSPage(ctx context.Context, target string, headers map[string]string) ([]byte, int, error) {
	var (
		lastBody []byte
		lastCode int
		lastErr  error
	)
	for attempt := 0; attempt < kvsFetchAttempts; attempt++ {
		if err := ctx.Err(); err != nil {
			return nil, 0, err
		}

		body, code, err := httpx.StreamingClient.FastGet(ctx, target, headers, 2*1024*1024)
		if err == nil && code < 400 && len(body) > 0 {
			return body, code, nil
		}

		lastBody, lastCode, lastErr = body, code, err
		if err == nil {
			switch code {
			case http.StatusForbidden,
				http.StatusRequestTimeout,
				http.StatusTooEarly,
				http.StatusTooManyRequests,
				http.StatusInternalServerError,
				http.StatusBadGateway,
				http.StatusServiceUnavailable,
				http.StatusGatewayTimeout:
				lastErr = fmt.Errorf("upstream status %d", code)
			default:
				// A definitive 4xx (404/410) will not improve on retry.
				return body, code, nil
			}
		}

		select {
		case <-ctx.Done():
			return nil, lastCode, ctx.Err()
		case <-time.After(time.Duration(400*(attempt+1)) * time.Millisecond):
		}
	}
	if lastErr == nil {
		lastErr = fmt.Errorf("empty response (code: %d)", lastCode)
	}
	return lastBody, lastCode, lastErr
}

func cleanKvsUrl(u string, base *url.URL) string {
	cleaned := strings.TrimSpace(u)
	if cleaned == "" {
		return ""
	}
	cleaned = strings.ReplaceAll(cleaned, `\/`, `/`)
	cleaned = strings.ReplaceAll(cleaned, `&amp;`, `&`)
	cleaned = strings.ReplaceAll(cleaned, `\u0026`, `&`)

	if strings.HasPrefix(cleaned, "//") {
		return "https:" + cleaned
	}
	if strings.HasPrefix(cleaned, "/") {
		return fmt.Sprintf("%s://%s%s", base.Scheme, base.Host, cleaned)
	}
	// Resolve bare relative paths (e.g. "clip.mp4") against the source page.
	if !hasURLScheme(cleaned) {
		if ref, err := url.Parse(cleaned); err == nil && base != nil {
			return base.ResolveReference(ref).String()
		}
	}
	return cleaned
}

// kvsStreamLabel derives a quality label for the base rendition. KVS exposes the
// resolution in the file name (`..._360p.mp4`), so that is preferred; the
// declared `video_url_text` is used as a secondary hint. The old hardcoded
// "HD Quality" label was wrong for the base stream (usually 360p) and made
// quality pickers lie to the user.
func kvsStreamLabel(streamURL, body string) string {
	if m := kvsResRe.FindStringSubmatch(streamURL); len(m) > 1 {
		return strings.ToLower(m[1]) + "p"
	}
	if m := kvsMainTextRe.FindStringSubmatch(body); len(m) > 1 {
		label := strings.TrimSpace(m[1])
		switch strings.ToLower(label) {
		case "", "hd", "sd", "auto", "default":
		default:
			return label
		}
	}
	return "Auto"
}

// kvsResRe matches a resolution token such as "1080p" or "720 P" in either a
// quality label or the media file name.
var kvsResRe = regexp.MustCompile(`(?i)(\d{3,4})\s*p`)

// bestKvsQuality returns the URL of the highest-resolution rendition found,
// falling back to any available URL when no resolution can be detected.
func bestKvsQuality(qualities map[string]string) string {
	bestURL := ""
	bestScore := -1
	for label, u := range qualities {
		if strings.TrimSpace(u) == "" {
			continue
		}
		score := 0
		for _, m := range kvsResRe.FindAllStringSubmatch(label+" "+u, -1) {
			if v, err := strconv.Atoi(m[1]); err == nil && v > score && v <= 4320 {
				score = v
			}
		}
		if score > bestScore {
			bestScore = score
			bestURL = u
		}
	}
	return bestURL
}

func extractTitleFromSlug(rawURL string) string {
	parsed, err := url.Parse(rawURL)
	if err != nil {
		return ""
	}
	segments := strings.Split(strings.Trim(parsed.Path, "/"), "/")
	if len(segments) == 0 {
		return ""
	}

	var bestSlug string
	for _, seg := range segments {
		seg = strings.TrimSpace(seg)
		if seg == "" || seg == "videos" || seg == "video" || seg == "watch" || seg == "embed" || (strings.HasPrefix(seg, "video") && len(seg) < 15 && kvsVideoNumRe.MatchString(seg)) {
			continue
		}
		if len(seg) > len(bestSlug) {
			bestSlug = seg
		}
	}

	if bestSlug == "" {
		return ""
	}

	bestSlug = kvsExtRe.ReplaceAllString(bestSlug, "")
	parts := kvsDelimRe.Split(bestSlug, -1)
	var words []string
	for _, p := range parts {
		p = strings.TrimSpace(p)
		if p == "" {
			continue
		}
		if len(p) > 0 {
			words = append(words, strings.ToUpper(p[:1])+p[1:])
		}
	}
	return strings.Join(words, " ")
}
