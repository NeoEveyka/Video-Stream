package sites

import (
	"context"
	"fmt"
	"html"
	"net/url"
	"regexp"
	"strconv"
	"strings"
	"url-video-stream-server/internal/config"
	"url-video-stream-server/internal/httpx"
	"url-video-stream-server/internal/models"
)

var (
	// Precompiled AuntyMaza regex patterns
	amOgTitleRe      = regexp.MustCompile(`property="og:title"\s+content="([^"]+)"`)
	amHtmlTitleRe    = regexp.MustCompile(`(?i)<h1[^>]*class=["']entry-title["'][^>]*>(.*?)</h1>`)
	amTitleFallbackRe= regexp.MustCompile(`(?i)<title[^>]*>(.*?)</title>`)
	amTitleSuffixRe  = regexp.MustCompile(`\s*[-|–]\s*(?:Aunty\s*Maza|Watch Free.*)$`)

	amOgImgRe        = regexp.MustCompile(`property="og:image"\s+content="([^"]+)"`)
	amMainThumbRe    = regexp.MustCompile(`class="video-main-thumb"[^>]+(?:src|data-src)=["']([^"']+)["']`)
	amPosterImageRe  = regexp.MustCompile(`(?i)posterImage["']?\s*:\s*["']([^"']+)["']`)

	amIframeSrcRe    = regexp.MustCompile(`(?i)<iframe[^>]+src=["']([^"']+)["']`)
	amSourceTagRe    = regexp.MustCompile(`(?i)<source[^>]+(?:src|data-src)=["']([^"']+\.(?:mp4|m3u8)[^"']*)["']`)
	amVideoTagRe     = regexp.MustCompile(`(?i)<video[^>]+(?:src|data-src)=["']([^"']+\.(?:mp4|m3u8)[^"']*)["']`)

	// Dean Edwards packer tail regex (RE2 compatible, zero backreferences)
	amDeanTailRe     = regexp.MustCompile(`,\s*(\d+)\s*,\s*(\d+)\s*,\s*['"](.*?)['"]\.split\(['"]\|['"]\)`)
	amWordCharRe     = regexp.MustCompile(`\b([0-9a-zA-Z]+)\b`)
	amStreamFileRe   = regexp.MustCompile(`(?i)file\s*:\s*["'](https?://[^\s"'<>]+\.(?:m3u8|mp4)[^\s"'<>]*)["']`)
	amDirectM3u8Re   = regexp.MustCompile(`(?i)https?://[^\s"'<>]+\.m3u8[^\s"'<>]*`)
	amGenericMediaRe = regexp.MustCompile(`(?i)https?://[^\s"'<>\\]+\.(?:mp4|m3u8)(?:\?[^\s"'<>\\]*)?`)
)

type AuntyMazaExtractor struct{}

func NewAuntyMazaExtractor() *AuntyMazaExtractor {
	return &AuntyMazaExtractor{}
}

func (e *AuntyMazaExtractor) Name() string {
	return "auntymaza"
}

func (e *AuntyMazaExtractor) Domains() []string {
	return []string{
		"auntymaza.co.im",
		"www.auntymaza.co.im",
		"luluvido.com",
		"luluvdo.com",
		"lulustream.com",
	}
}

func (e *AuntyMazaExtractor) IsMatch(rawURL string) bool {
	lower := strings.ToLower(rawURL)
	return strings.Contains(lower, "auntymaza.co.im") ||
		strings.Contains(lower, "luluvido.com") ||
		strings.Contains(lower, "luluvdo.com") ||
		strings.Contains(lower, "lulustream.com")
}

func (e *AuntyMazaExtractor) Extract(ctx context.Context, rawURL string) (*models.ExtractResponse, error) {
	parsed, err := url.Parse(rawURL)
	if err != nil {
		return nil, fmt.Errorf("invalid URL: %v", err)
	}

	headers := map[string]string{
		"User-Agent":      "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36",
		"Referer":         "https://auntymaza.co.im/",
		"Accept":          "text/html,application/xhtml+xml,application/xml;q=0.9,image/avif,image/webp,*/*;q=0.8",
		"Accept-Language": "en-US,en;q=0.9",
	}

	lowerURL := strings.ToLower(rawURL)
	isDirectEmbed := strings.Contains(lowerURL, "luluvido.com") ||
		strings.Contains(lowerURL, "luluvdo.com") ||
		strings.Contains(lowerURL, "lulustream.com")

	title := ""
	thumb := ""
	embedURL := ""

	if isDirectEmbed {
		embedURL = rawURL
		title = "AuntyMaza Stream"
	} else {
		// 1. Fetch AuntyMaza page
		bodyBytes, code, err := httpx.DefaultClient.FastGet(ctx, rawURL, headers, 512*1024)
		if (err != nil || code >= 400) && !strings.Contains(rawURL, "workers.dev") && !strings.Contains(rawURL, "surify.online") {
			cfURL := fmt.Sprintf("%s%s&referer=%s", config.CFWorkerProxyBase, url.QueryEscape(rawURL), url.QueryEscape("https://auntymaza.co.im/"))
			bodyBytes, code, err = httpx.DefaultClient.FastGet(ctx, cfURL, headers, 512*1024)
		}
		if err != nil || code >= 400 {
			return nil, fmt.Errorf("failed to fetch auntymaza page: %v (code: %d)", err, code)
		}
		body := string(bodyBytes)
		cleanBody := strings.ReplaceAll(body, `\/`, `/`)

		// Title Extraction
		if m := amOgTitleRe.FindStringSubmatch(cleanBody); len(m) > 1 {
			title = strings.TrimSpace(html.UnescapeString(m[1]))
		} else if m := amHtmlTitleRe.FindStringSubmatch(cleanBody); len(m) > 1 {
			title = strings.TrimSpace(html.UnescapeString(m[1]))
		} else if m := amTitleFallbackRe.FindStringSubmatch(cleanBody); len(m) > 1 {
			title = strings.TrimSpace(html.UnescapeString(m[1]))
		}
		title = strings.TrimSpace(amTitleSuffixRe.ReplaceAllString(title, ""))
		if title == "" {
			title = "AuntyMaza Video"
		}

		// Thumbnail Extraction
		if m := amPosterImageRe.FindStringSubmatch(cleanBody); len(m) > 1 {
			thumb = m[1]
		} else if m := amOgImgRe.FindStringSubmatch(cleanBody); len(m) > 1 {
			thumb = m[1]
		} else if m := amMainThumbRe.FindStringSubmatch(cleanBody); len(m) > 1 {
			thumb = m[1]
		}

		// Extract Embed iframe
		if m := amIframeSrcRe.FindStringSubmatch(cleanBody); len(m) > 1 {
			embedURL = m[1]
		}

		// If no iframe, check direct source/video tags
		if embedURL == "" {
			if m := amSourceTagRe.FindStringSubmatch(cleanBody); len(m) > 1 {
				return e.buildResponse(rawURL, m[1], title, thumb, "https://auntymaza.co.im/")
			}
			if m := amVideoTagRe.FindStringSubmatch(cleanBody); len(m) > 1 {
				return e.buildResponse(rawURL, m[1], title, thumb, "https://auntymaza.co.im/")
			}
		}
	}

	if embedURL == "" {
		return nil, fmt.Errorf("no playable stream or embed iframe found on AuntyMaza page")
	}

	// 2. Fetch Embed URL (e.g. luluvido/luluvdo)
	embedHeaders := map[string]string{
		"User-Agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36",
		"Referer":    "https://auntymaza.co.im/",
	}
	embedBytes, embedCode, embedErr := httpx.DefaultClient.FastGet(ctx, embedURL, embedHeaders, 512*1024)
	if (embedErr != nil || embedCode >= 400) && !strings.Contains(embedURL, "workers.dev") && !strings.Contains(embedURL, "surify.online") {
		cfURL := fmt.Sprintf("%s%s&referer=%s", config.CFWorkerProxyBase, url.QueryEscape(embedURL), url.QueryEscape("https://auntymaza.co.im/"))
		embedBytes, embedCode, embedErr = httpx.DefaultClient.FastGet(ctx, cfURL, embedHeaders, 512*1024)
	}
	if embedErr != nil || embedCode >= 400 {
		return nil, fmt.Errorf("failed to fetch embed player: %v (code: %d)", embedErr, embedCode)
	}
	embedBody := string(embedBytes)

	// 3. Unpack Dean Edwards packed JavaScript if present
	streamURL := ""
	unpacked := e.unpackDeanEdwards(embedBody)

	// Check file: "https://...m3u8"
	if m := amStreamFileRe.FindStringSubmatch(unpacked); len(m) > 1 {
		streamURL = m[1]
	} else if m := amDirectM3u8Re.FindString(unpacked); m != "" {
		streamURL = m
	} else if m := amGenericMediaRe.FindString(unpacked); m != "" {
		streamURL = m
	}

	// If not found in unpacked, search raw embedBody
	if streamURL == "" {
		if m := amStreamFileRe.FindStringSubmatch(embedBody); len(m) > 1 {
			streamURL = m[1]
		} else if m := amDirectM3u8Re.FindString(embedBody); m != "" {
			streamURL = m
		}
	}

	if streamURL == "" {
		return nil, fmt.Errorf("no media stream found in player embed")
	}

	// Extract thumbnail from embed if missing
	if thumb == "" {
		if m := amOgImgRe.FindStringSubmatch(embedBody); len(m) > 1 {
			thumb = m[1]
		}
	}

	refererHost := "https://luluvido.com/"
	if parsedEmbed, err := url.Parse(embedURL); err == nil && parsedEmbed.Host != "" {
		refererHost = fmt.Sprintf("%s://%s/", parsedEmbed.Scheme, parsedEmbed.Host)
	}

	_ = parsed
	return e.buildResponse(rawURL, streamURL, title, thumb, refererHost)
}

func (e *AuntyMazaExtractor) buildResponse(rawURL, streamURL, title, thumb, refererHost string) (*models.ExtractResponse, error) {
	format := "mp4"
	if strings.Contains(strings.ToLower(streamURL), ".m3u8") {
		format = "m3u8"
	}

	reqHeaders := map[string]string{
		"Referer":    refererHost,
		"Origin":     strings.TrimRight(refererHost, "/"),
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
		Headers:      reqHeaders,
		NeedsProxy:   true, // Required because upstream CDN requires spoofed Referer
		Message:      "Extracted via High-Speed AuntyMaza Engine ⚡",
	}, nil
}

// toBaseN converts an integer to a string in base-N (0-9a-zA-Z)
func toBaseN(num int, base int) string {
	const digits = "0123456789abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ"
	if num == 0 || base <= 0 || base > len(digits) {
		return "0"
	}
	res := make([]byte, 0, 10)
	for num > 0 {
		res = append(res, digits[num%base])
		num /= base
	}
	for i, j := 0, len(res)-1; i < j; i, j = i+1, j-1 {
		res[i], res[j] = res[j], res[i]
	}
	return string(res)
}

// unpackDeanEdwards unpacks standard Dean Edwards packed javascript
func (e *AuntyMazaExtractor) unpackDeanEdwards(script string) string {
	callIdx := strings.Index(script, "eval(function(p,a,c,k,e,d)")
	if callIdx < 0 {
		callIdx = strings.Index(script, "function(p,a,c,k,e,d)")
	}
	if callIdx < 0 {
		return script
	}

	sub := script[callIdx:]
	openIdx := strings.Index(sub, "}(")
	if openIdx < 0 {
		return script
	}
	argStart := callIdx + openIdx + 2

	loc := amDeanTailRe.FindStringSubmatchIndex(script[argStart:])
	if len(loc) < 8 {
		return script
	}

	tailStart := argStart + loc[0]
	p := strings.Trim(script[argStart:tailStart], "'\"\r\n\t ")

	matches := amDeanTailRe.FindStringSubmatch(script[argStart:])
	if len(matches) < 4 {
		return script
	}

	a, _ := strconv.Atoi(matches[1])
	c, _ := strconv.Atoi(matches[2])
	if a <= 0 || c <= 0 {
		return script
	}
	k := strings.Split(matches[3], "|")

	lookup := make(map[string]string, c)
	for idx := c - 1; idx >= 0; idx-- {
		token := toBaseN(idx, a)
		if idx < len(k) && k[idx] != "" {
			lookup[token] = k[idx]
		}
	}

	return amWordCharRe.ReplaceAllStringFunc(p, func(word string) string {
		if rep, ok := lookup[word]; ok {
			return rep
		}
		return word
	})
}
