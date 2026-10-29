package sites

import (
	"context"
	"encoding/base64"
	"fmt"
	"html"
	"net/url"
	"regexp"
	"strings"
	"sync"
	"url-video-stream-server/internal/httpx"
	"url-video-stream-server/internal/models"
)

var (
	// Precompiled universal regex patterns for single-pass hyper-speed parsing
	uOgTitleRe       = regexp.MustCompile(`property="og:title"\s+content="([^"]+)"`)
	uTitleRe         = regexp.MustCompile(`<title[^>]*>(.*?)</title>`)
	uMetaThumbRe     = regexp.MustCompile(`(?i)<meta\s+[^>]*itemprop=["']thumbnailUrl["'][^>]*content=["']([^"']+)["']|<meta\s+[^>]*content=["']([^"']+)["'][^>]*itemprop=["']thumbnailUrl["']`)
	uOgImgRe         = regexp.MustCompile(`(?:property="og:image"|name="twitter:image")\s+content="([^"]+)"`)
	uPosterRe        = regexp.MustCompile(`(?:poster|data-poster)=["']([^"']+)["']`)
	uMetaContentRe   = regexp.MustCompile(`(?i)<meta\s+[^>]*itemprop=["']contentUrl["'][^>]*content=["']([^"']+)["']|<meta\s+[^>]*content=["']([^"']+)["'][^>]*itemprop=["']contentUrl["']`)
	uDataSourcesRe   = regexp.MustCompile(`data-sources=["'](?:\[&quot;|\[")([^"&]+)(?:&quot;\]|"\])["']`)
	uCleanTubeRe     = regexp.MustCompile(`player-x\.php\?q=([A-Za-z0-9+/=]+)`)
	uSrcCleanTubeRe  = regexp.MustCompile(`src=[\"\']([^\"\']+\.(?:mp4|m3u8)[^\"\']*)[\"\']`)
	uKvsVidRe        = regexp.MustCompile(`video_url\s*:\s*['"]([^'"]+)['"]`)
	uTagRe           = regexp.MustCompile(`<(?:video|source)[^>]+(?:src|data-src|data-video|data-lazy-src)=["']([^"']+\.(?:mp4|m3u8|webm|mov|mkv)[^"']*)["']`)
	uSchemaRe        = regexp.MustCompile(`"(?:contentUrl|streamUrl|videoUrl|downloadUrl)"\s*:\s*"([^"]+)"`)
	uJsConfigRe      = regexp.MustCompile(`(?:file|source|src|url)\s*:\s*["']([^"']+\.(?:mp4|m3u8)[^"']*)["']`)
	uHlsLoadRe       = regexp.MustCompile(`loadSource\s*\(\s*["']([^"']+\.m3u8[^"']*)["']\s*\)`)
	uOgVideoRe       = regexp.MustCompile(`property="og:video(?::secure_url)?"\s+content="([^"]+)"`)
	uOgVideoCheckRe  = regexp.MustCompile(`\.(?:mp4|m3u8|webm|mov|mkv)(?:\?|$)`)
	uM3u8Re          = regexp.MustCompile(`https?://[^\s"'<>\\]+\.m3u8(?:\?[^\s"'<>\\]*)?`)
	uMediaMp4Re      = regexp.MustCompile(`https?://[^\s"'<>\\]+\.mp4(?:\?[^\s"'<>\\]*)?`)
	uIframeRe        = regexp.MustCompile(`(?i)<iframe[^>]+src=["']([^"']+)["']`)
	uDeanEdwardsRe   = regexp.MustCompile(`\}\('((?:[^'\\]|\\.)*)',\s*(\d+),\s*(\d+),\s*'((?:[^'\\]|\\.)*)'\.split\('\|'\)`)
	uDeanWordRe      = regexp.MustCompile(`\b\w+\b`)
	uDeanExtractRe   = regexp.MustCompile(`(?:file|source|src|url)\s*:\s*["']([^"']+\.(?:mp4|m3u8)[^"']*)["']`)
	uDeanAnyStreamRe = regexp.MustCompile(`https?://[^\s"'<>]+\.(?:mp4|m3u8)[^\s"'<>]*`)

	// Subtitles & Multi-Quality Regexes
	uTrackSimpleRe   = regexp.MustCompile(`(?i)<track\s+[^>]*src=["']([^"']+)["'][^>]*>`)
	uTrackLabelRe    = regexp.MustCompile(`(?i)label=["']([^"']+)["']`)
	uTrackLangRe     = regexp.MustCompile(`(?i)srclang=["']([^"']+)["']`)
	uJsTrackRe       = regexp.MustCompile(`(?i)(?:file|src)\s*:\s*["']([^"']+\.(?:vtt|srt)[^"']*)["'][^}]*?(?:label|title|language|srclang)\s*:\s*["']([^"']+)["']`)
	uJsTrackRe2      = regexp.MustCompile(`(?i)(?:label|title|language|srclang)\s*:\s*["']([^"']+)["'][^}]*?(?:file|src)\s*:\s*["']([^"']+\.(?:vtt|srt)[^"']*)["']`)
	uHlsStreamInfRe  = regexp.MustCompile(`(?i)#EXT-X-STREAM-INF:[^\n]*?RESOLUTION=\d+x(\d+)[^\n]*\n\s*([^\s#]+)`)
	uHlsSubMediaRe1  = regexp.MustCompile(`(?i)#EXT-X-MEDIA:TYPE=SUBTITLES[^\n]*?NAME="([^"]+)"[^\n]*?URI="([^"]+)"`)
	uHlsSubMediaRe2  = regexp.MustCompile(`(?i)#EXT-X-MEDIA:TYPE=SUBTITLES[^\n]*?URI="([^"]+)"[^\n]*?NAME="([^"]+)"`)
)

type UniversalExtractor struct{}

func NewUniversalExtractor() *UniversalExtractor {
	return &UniversalExtractor{}
}

func (e *UniversalExtractor) Name() string {
	return "universal"
}

func (e *UniversalExtractor) Domains() []string {
	return []string{"*"}
}

func (e *UniversalExtractor) IsMatch(_ string) bool {
	return true
}

func (e *UniversalExtractor) Extract(ctx context.Context, rawURL string) (*models.ExtractResponse, error) {
	parsed, err := url.Parse(rawURL)
	if err != nil {
		return nil, fmt.Errorf("invalid URL: %v", err)
	}

	headers := map[string]string{
		"User-Agent":      "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36",
		"Accept":          "text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8",
		"Accept-Language": "en-US,en;q=0.9",
	}

	bodyBytes, code, err := httpx.DefaultClient.FastGet(ctx, rawURL, headers, 512*1024)
	if err != nil || code >= 400 {
		return nil, fmt.Errorf("failed to fetch target page: %v (code: %d)", err, code)
	}
	body := string(bodyBytes)

	// 1. Title Extraction
	title := ""
	if match := uOgTitleRe.FindStringSubmatch(body); len(match) > 1 {
		title = strings.TrimSpace(html.UnescapeString(match[1]))
	} else if match := uTitleRe.FindStringSubmatch(body); len(match) > 1 {
		title = strings.TrimSpace(html.UnescapeString(match[1]))
	}
	if title == "" {
		title = parsed.Host
	}

	// 2. Thumbnail Extraction
	thumb := ""
	if match := uMetaThumbRe.FindStringSubmatch(body); len(match) > 1 {
		thumb = match[1]
		if thumb == "" && len(match) > 2 {
			thumb = match[2]
		}
	}
	if thumb == "" {
		if match := uOgImgRe.FindStringSubmatch(body); len(match) > 1 {
			thumb = match[1]
		} else if match := uPosterRe.FindStringSubmatch(body); len(match) > 1 {
			thumb = match[1]
		}
	}
	thumb = cleanStreamUrl(thumb, parsed)

	// 3. Media Stream URL Detection (Multi-Strategy with parallel iframe speculative execution)
	streamURL, iframeThumb := e.extractStreamFromHTML(body, parsed)
	if streamURL == "" {
		// 4. Parallel Recursive Iframe Embed Resolver (Depth 1)
		streamURL, iframeThumb = e.tryExtractIframeParallel(ctx, body, parsed)
	}
	if thumb == "" && iframeThumb != "" {
		thumb = iframeThumb
	}

	if streamURL == "" {
		return &models.ExtractResponse{
			Success:      false,
			OriginalURL:  rawURL,
			Title:        title,
			ThumbnailURL: thumb,
			Message:      "No direct media stream found on page.",
		}, fmt.Errorf("no direct media stream found")
	}

	streamURL = cleanStreamUrl(streamURL, parsed)

	format := "mp4"
	if strings.Contains(strings.ToLower(streamURL), ".m3u8") {
		format = "m3u8"
	} else if strings.Contains(strings.ToLower(streamURL), ".mpd") {
		format = "mpd"
	}

	reqHeaders := map[string]string{
		"Referer":    rawURL,
		"Origin":     fmt.Sprintf("%s://%s", parsed.Scheme, parsed.Host),
		"User-Agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36",
	}

	// 4. Subtitle and Multi-Quality parsing from HTML/JS
	qualities, subtitles := e.extractTracksAndQualities(body, parsed)

	// If HLS Master Playlist, inspect renditions and subtitle tracks
	if format == "m3u8" {
		hlsQuals, hlsSubs := parseHlsManifest(ctx, streamURL, reqHeaders)
		for k, v := range hlsQuals {
			if qualities[k] == "" {
				qualities[k] = v
			}
		}
		for k, v := range hlsSubs {
			if subtitles[k] == "" {
				subtitles[k] = v
			}
		}
	}

	// Build SubtitleTracks structured list
	var subTracks []models.SubtitleTrack
	for lang, subUrl := range subtitles {
		subTracks = append(subTracks, models.SubtitleTrack{
			Language: lang,
			URL:      subUrl,
			Label:    lang,
			Format:   "vtt",
		})
	}

	return &models.ExtractResponse{
		Success:        true,
		OriginalURL:    rawURL,
		PlayableURL:    streamURL,
		Format:         format,
		Title:          title,
		ThumbnailURL:   thumb,
		Category:       "General",
		Qualities:      qualities,
		Subtitles:      subtitles,
		SubtitleTracks: subTracks,
		Headers:        reqHeaders,
		Message:        "Universal media stream resolved in hyper-speed 🚀",
	}, nil
}

// extractStreamFromHTML performs deep multi-layer stream parsing on an HTML document
func (e *UniversalExtractor) extractStreamFromHTML(body string, base *url.URL) (string, string) {
	cleanBody := strings.ReplaceAll(body, `\/`, `/`)
	cleanBody = strings.ReplaceAll(cleanBody, `&amp;`, `&`)
	streamURL := ""
	thumb := ""

	// Check 0: Meta itemprop contentUrl / contentURL
	if match := uMetaContentRe.FindStringSubmatch(cleanBody); len(match) > 1 {
		cand := match[1]
		if cand == "" && len(match) > 2 {
			cand = match[2]
		}
		if cand != "" && !strings.Contains(cand, "/embed/") {
			streamURL = cand
		}
	}

	// Check 0b: Player data-sources="[&quot;https://...&quot;]"
	if streamURL == "" {
		if match := uDataSourcesRe.FindStringSubmatch(cleanBody); len(match) > 1 {
			streamURL = match[1]
		}
	}

	// Check 0c: Clean-tube player base64 query strings
	if streamURL == "" {
		if m := uCleanTubeRe.FindStringSubmatch(cleanBody); len(m) > 1 {
			if decoded, decErr := base64.StdEncoding.DecodeString(m[1]); decErr == nil {
				decStr := string(decoded)
				if sm := uSrcCleanTubeRe.FindStringSubmatch(decStr); len(sm) > 1 {
					streamURL = sm[1]
				}
			}
		}
	}

	// Check 0d: KVS / Tube flashvars video_url
	if streamURL == "" {
		if match := uKvsVidRe.FindStringSubmatch(cleanBody); len(match) > 1 {
			cand := match[1]
			if !strings.HasSuffix(cand, ".jpg") && !strings.HasSuffix(cand, ".png") {
				streamURL = cand
			}
		}
	}

	// Check A: HTML5 video tag or source tag (src, data-src, data-video, data-lazy-src)
	if streamURL == "" {
		if match := uTagRe.FindStringSubmatch(cleanBody); len(match) > 1 {
			streamURL = match[1]
		}
	}

	// Check B: Schema.org VideoObject contentUrl or embedUrl
	if streamURL == "" {
		if match := uSchemaRe.FindStringSubmatch(cleanBody); len(match) > 1 {
			cand := match[1]
			if strings.HasPrefix(cand, "http") && !strings.Contains(cand, "/embed/") {
				streamURL = cand
			}
		}
	}

	// Check C: JavaScript player configuration variables (JWPlayer, VideoJS, Plyr, Hls.js)
	if streamURL == "" {
		if match := uJsConfigRe.FindStringSubmatch(cleanBody); len(match) > 1 {
			streamURL = match[1]
		}
	}
	if streamURL == "" {
		if match := uHlsLoadRe.FindStringSubmatch(cleanBody); len(match) > 1 {
			streamURL = match[1]
		}
	}

	// Check D: Dean Edwards Packer Unpacker
	if streamURL == "" && strings.Contains(cleanBody, "eval(function(p,a,c,k,e,d)") {
		unpacked := unpackDeanEdwards(cleanBody)
		if unpacked != "" {
			if m := uDeanExtractRe.FindStringSubmatch(unpacked); len(m) > 1 {
				streamURL = m[1]
			} else if m := uDeanAnyStreamRe.FindString(unpacked); m != "" {
				streamURL = m
			}
		}
	}

	// Check E: og:video
	if streamURL == "" {
		if match := uOgVideoRe.FindStringSubmatch(cleanBody); len(match) > 1 {
			cand := match[1]
			if uOgVideoCheckRe.MatchString(cand) &&
				!strings.Contains(cand, "/embed/") && !strings.Contains(cand, "player.") {
				streamURL = cand
			}
		}
	}

	// Check F: Direct HLS m3u8 search (prioritize .m3u8 over static mp4 files)
	if streamURL == "" {
		if match := uM3u8Re.FindString(cleanBody); match != "" {
			streamURL = match
		}
	}

	// Check G: Direct MP4 search in cleaned body (excluding trailers/previews)
	if streamURL == "" {
		for _, m := range uMediaMp4Re.FindAllString(cleanBody, 5) {
			if !strings.Contains(m, "preview") && !strings.Contains(m, "trailer") && !strings.Contains(m, "/ads/") {
				streamURL = m
				break
			}
		}
	}

	return streamURL, thumb
}

type iframeResult struct {
	stream string
	thumb  string
}

// tryExtractIframeParallel resolves embedded iframe players concurrently for ultra-low latency
func (e *UniversalExtractor) tryExtractIframeParallel(ctx context.Context, pageHTML string, pageURL *url.URL) (string, string) {
	matches := uIframeRe.FindAllStringSubmatch(pageHTML, 8)
	if len(matches) == 0 {
		return "", ""
	}

	var validIframes []string
	for _, m := range matches {
		rawIframe := m[1]
		if strings.HasPrefix(rawIframe, "//") {
			rawIframe = "https:" + rawIframe
		} else if strings.HasPrefix(rawIframe, "/") {
			rawIframe = fmt.Sprintf("%s://%s%s", pageURL.Scheme, pageURL.Host, rawIframe)
		}

		lower := strings.ToLower(rawIframe)
		if strings.Contains(lower, "google") || strings.Contains(lower, "facebook") ||
			strings.Contains(lower, "twitter") || strings.Contains(lower, "disqus") ||
			strings.Contains(lower, "doubleclick") || strings.Contains(lower, "analytics") ||
			strings.Contains(lower, "about:blank") || strings.Contains(lower, "recaptcha") ||
			strings.Contains(lower, "turnstile") || strings.Contains(lower, "ads") {
			continue
		}
		validIframes = append(validIframes, rawIframe)
	}

	if len(validIframes) == 0 {
		return "", ""
	}

	raceCtx, cancel := context.WithCancel(ctx)
	defer cancel()

	resChan := make(chan iframeResult, len(validIframes))
	var wg sync.WaitGroup

	for _, iframeURL := range validIframes {
		wg.Add(1)
		go func(target string) {
			defer wg.Done()
			iframeParsed, pErr := url.Parse(target)
			if pErr != nil {
				return
			}

			iframeHeaders := map[string]string{
				"User-Agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36",
				"Referer":    pageURL.String(),
			}

			bBytes, code, err := httpx.DefaultClient.FastGet(raceCtx, target, iframeHeaders, 256*1024)
			if err != nil || code >= 400 {
				return
			}

			stream, thumb := e.extractStreamFromHTML(string(bBytes), iframeParsed)
			if stream != "" {
				select {
				case resChan <- iframeResult{stream: stream, thumb: thumb}:
					cancel() // Stop remaining goroutines
				case <-raceCtx.Done():
				}
			}
		}(iframeURL)
	}

	// Closer goroutine
	go func() {
		wg.Wait()
		close(resChan)
	}()

	for res := range resChan {
		if res.stream != "" {
			return res.stream, res.thumb
		}
	}

	return "", ""
}

// unpackDeanEdwards decompresses Javascript obfuscated via Dean Edwards packer
func unpackDeanEdwards(script string) string {
	matches := uDeanEdwardsRe.FindAllStringSubmatch(script, -1)
	if len(matches) == 0 {
		return ""
	}

	var results []string
	for _, m := range matches {
		if len(m) < 5 {
			continue
		}
		p := m[1]
		var a, c int
		fmt.Sscanf(m[2], "%d", &a)
		fmt.Sscanf(m[3], "%d", &c)
		if a < 2 || a > 62 || c <= 0 {
			continue
		}

		k := strings.Split(m[4], "|")
		unpacked := uDeanWordRe.ReplaceAllStringFunc(p, func(token string) string {
			idx := baseToInt(token, a)
			if idx >= 0 && idx < len(k) && k[idx] != "" {
				return k[idx]
			}
			return token
		})
		results = append(results, unpacked)
	}
	return strings.Join(results, "\n")
}

func baseToInt(s string, radix int) int {
	const chars = "0123456789abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ"
	res := 0
	for _, ch := range s {
		idx := strings.IndexRune(chars[:radix], ch)
		if idx == -1 {
			return -1
		}
		res = res*radix + idx
	}
	return res
}

func cleanStreamUrl(u string, base *url.URL) string {
	cleaned := strings.TrimSpace(u)
	if cleaned == "" {
		return ""
	}
	cleaned = strings.ReplaceAll(cleaned, `\/`, `/`)
	cleaned = strings.ReplaceAll(cleaned, `&amp;`, `&`)
	cleaned = strings.ReplaceAll(cleaned, `&amp%3B`, `&`)
	cleaned = strings.ReplaceAll(cleaned, `&amp%3b`, `&`)
	cleaned = strings.ReplaceAll(cleaned, `\u0026amp;`, `&`)
	cleaned = strings.ReplaceAll(cleaned, `\u0026`, `&`)

	if strings.HasPrefix(cleaned, "//") {
		return "https:" + cleaned
	}
	if strings.HasPrefix(cleaned, "/") {
		return fmt.Sprintf("%s://%s%s", base.Scheme, base.Host, cleaned)
	}
	// Bare relative paths (e.g. "mov_bbb.mp4" or "media/clip.mp4") must be
	// resolved against the page they were scraped from. Returning them as-is
	// produced unplayable URLs for the client (ExoPlayer needs an absolute URL).
	if !hasURLScheme(cleaned) {
		if ref, err := url.Parse(cleaned); err == nil && base != nil {
			return base.ResolveReference(ref).String()
		}
	}
	return cleaned
}

// hasURLScheme reports whether the value is already an absolute URL (or an
// inline data/blob source) that must not be resolved against a base page.
func hasURLScheme(v string) bool {
	lower := strings.ToLower(strings.TrimSpace(v))
	for _, p := range []string{"http://", "https://", "data:", "blob:", "file:"} {
		if strings.HasPrefix(lower, p) {
			return true
		}
	}
	return false
}

func (e *UniversalExtractor) extractTracksAndQualities(body string, base *url.URL) (map[string]string, map[string]string) {
	subtitles := make(map[string]string)
	qualities := make(map[string]string)

	// 1. HTML <track> tags
	for _, match := range uTrackSimpleRe.FindAllStringSubmatch(body, -1) {
		fullTag := match[0]
		src := match[1]
		label := "Subtitle"
		if lMatch := uTrackLabelRe.FindStringSubmatch(fullTag); len(lMatch) > 1 {
			label = lMatch[1]
		} else if langMatch := uTrackLangRe.FindStringSubmatch(fullTag); len(langMatch) > 1 {
			label = strings.ToUpper(langMatch[1])
		}
		cleanSrc := cleanStreamUrl(src, base)
		if cleanSrc != "" {
			subtitles[label] = cleanSrc
		}
	}

	// 2. JS Player Subtitle configs
	for _, match := range uJsTrackRe.FindAllStringSubmatch(body, -1) {
		src := cleanStreamUrl(match[1], base)
		label := strings.TrimSpace(match[2])
		if src != "" && label != "" {
			subtitles[label] = src
		}
	}
	for _, match := range uJsTrackRe2.FindAllStringSubmatch(body, -1) {
		label := strings.TrimSpace(match[1])
		src := cleanStreamUrl(match[2], base)
		if src != "" && label != "" {
			subtitles[label] = src
		}
	}

	// 3. HTML <source> with quality labels
	srcQualRe := regexp.MustCompile(`(?i)<source[^>]+src=["']([^"']+)["'][^>]+(?:label|res|size|title)=["']([^"']+)["']`)
	for _, match := range srcQualRe.FindAllStringSubmatch(body, -1) {
		src := cleanStreamUrl(match[1], base)
		res := strings.TrimSpace(match[2])
		if !strings.HasSuffix(strings.ToLower(res), "p") && len(res) <= 4 {
			res = res + "p"
		}
		if src != "" && res != "" {
			qualities[res] = src
		}
	}

	return qualities, subtitles
}

func parseHlsManifest(ctx context.Context, masterUrl string, baseHeaders map[string]string) (map[string]string, map[string]string) {
	qualities := make(map[string]string)
	subtitles := make(map[string]string)

	parsedBase, err := url.Parse(masterUrl)
	if err != nil {
		return qualities, subtitles
	}

	bodyBytes, code, err := httpx.DefaultClient.FastGet(ctx, masterUrl, baseHeaders, 64*1024)
	if err != nil || code >= 400 {
		return qualities, subtitles
	}
	body := string(bodyBytes)
	if !strings.Contains(body, "#EXTM3U") {
		return qualities, subtitles
	}

	for _, match := range uHlsStreamInfRe.FindAllStringSubmatch(body, -1) {
		if len(match) > 2 {
			height := match[1] + "p"
			streamURI := match[2]
			fullURI := resolveHlsUri(parsedBase, streamURI)
			if fullURI != "" {
				qualities[height] = fullURI
			}
		}
	}

	for _, match := range uHlsSubMediaRe1.FindAllStringSubmatch(body, -1) {
		if len(match) > 2 {
			name := match[1]
			subURI := match[2]
			fullSubURI := resolveHlsUri(parsedBase, subURI)
			if fullSubURI != "" {
				subtitles[name] = fullSubURI
			}
		}
	}

	for _, match := range uHlsSubMediaRe2.FindAllStringSubmatch(body, -1) {
		if len(match) > 2 {
			subURI := match[1]
			name := match[2]
			fullSubURI := resolveHlsUri(parsedBase, subURI)
			if fullSubURI != "" && subtitles[name] == "" {
				subtitles[name] = fullSubURI
			}
		}
	}

	return qualities, subtitles
}

func resolveHlsUri(base *url.URL, ref string) string {
	ref = strings.TrimSpace(ref)
	if ref == "" {
		return ""
	}
	if strings.HasPrefix(ref, "http://") || strings.HasPrefix(ref, "https://") {
		return ref
	}
	refURL, err := url.Parse(ref)
	if err != nil {
		return ""
	}
	return base.ResolveReference(refURL).String()
}
