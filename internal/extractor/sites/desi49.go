package sites

import (
	"context"
	"fmt"
	"html"
	"net/url"
	"regexp"
	"strings"
	"url-video-stream-server/internal/config"
	"url-video-stream-server/internal/httpx"
	"url-video-stream-server/internal/models"
)

var (
	// Precompiled Desi49 regex patterns
	d49MetaContentURLRe = regexp.MustCompile(`(?i)<meta\s+itemprop=["']contentURL["']\s+content=["']([^"']+)["']`)
	d49OgTitleRe      = regexp.MustCompile(`property="og:title"\s+content="([^"]+)"`)
	d49HtmlTitleRe    = regexp.MustCompile(`(?i)<title[^>]*>(.*?)</title>`)
	d49TitleSuffixRe  = regexp.MustCompile(`\s*[-|–]\s*(?:Desi49|Watch Free.*)$`)
	d49OgImgRe        = regexp.MustCompile(`property="og:image"\s+content="([^"]+)"`)
	d49PosterImageRe  = regexp.MustCompile(`(?i)posterImage["']?\s*:\s*["']([^"']+)["']`)
	d49SourceTagRe    = regexp.MustCompile(`(?i)<source[^>]+(?:src|data-src)=["']([^"']+\.(?:mp4|m3u8)[^"']*)["']`)
	d49VideoTagRe     = regexp.MustCompile(`(?i)<video[^>]+(?:src|data-src)=["']([^"']+\.(?:mp4|m3u8)[^"']*)["']`)
	d49PvtCdnDirectRe = regexp.MustCompile(`(?i)https?://[a-zA-Z0-9\.\-_]*pvtcdn[a-zA-Z0-9\.\-_]*/[^\s"'<>]+\.(?:mp4|m3u8)[^\s"'<>]*`)
	d49GenericMediaRe = regexp.MustCompile(`(?i)https?://[^\s"'<>\\]+\.(?:mp4|m3u8)(?:\?[^\s"'<>\\]*)?`)
)

type Desi49Extractor struct{}

func NewDesi49Extractor() *Desi49Extractor {
	return &Desi49Extractor{}
}

func (e *Desi49Extractor) Name() string {
	return "desi49"
}

func (e *Desi49Extractor) Domains() []string {
	return []string{
		"desi49.nl",
		"www.desi49.nl",
	}
}

func (e *Desi49Extractor) IsMatch(rawURL string) bool {
	lower := strings.ToLower(rawURL)
	return strings.Contains(lower, "desi49.nl")
}

func (e *Desi49Extractor) Extract(ctx context.Context, rawURL string) (*models.ExtractResponse, error) {
	parsed, err := url.Parse(rawURL)
	if err != nil {
		return nil, fmt.Errorf("invalid URL: %v", err)
	}

	headers := map[string]string{
		"User-Agent":      "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36",
		"Referer":         "https://www.desi49.nl/",
		"Accept":          "text/html,application/xhtml+xml,application/xml;q=0.9,image/avif,image/webp,*/*;q=0.8",
		"Accept-Language": "en-US,en;q=0.9",
	}

	candReqs := []httpx.CandidateRequest{
		{
			URL:     fmt.Sprintf("%s%s&referer=%s", config.CFWorkerProxyBase, url.QueryEscape(rawURL), url.QueryEscape("https://www.desi49.nl/")),
			Headers: headers,
		},
		{
			URL:     rawURL,
			Headers: headers,
		},
	}
	raceRes, raceErr := httpx.DefaultClient.RaceFetch(ctx, candReqs, func(status int, b []byte) bool {
		return status == 200 && len(b) > 1024
	})

	var bodyBytes []byte
	if raceErr == nil && raceRes != nil && len(raceRes.Body) > 0 {
		bodyBytes = raceRes.Body
	} else {
		// Fallback to sequential
		var code int
		bodyBytes, code, err = httpx.DefaultClient.FastGet(ctx, rawURL, headers, 512*1024)
		if (err != nil || code >= 400) && !strings.Contains(rawURL, "workers.dev") && !strings.Contains(rawURL, "surify.online") {
			cfURL := fmt.Sprintf("%s%s&referer=%s", config.CFWorkerProxyBase, url.QueryEscape(rawURL), url.QueryEscape("https://www.desi49.nl/"))
			bodyBytes, code, err = httpx.DefaultClient.FastGet(ctx, cfURL, headers, 512*1024)
		}
		if err != nil || code >= 400 {
			return nil, fmt.Errorf("failed to fetch desi49 page: %v (code: %d)", err, code)
		}
	}
	body := string(bodyBytes)
	cleanBody := strings.ReplaceAll(body, `\/`, `/`)

	// 1. Title Extraction
	title := ""
	if m := d49OgTitleRe.FindStringSubmatch(cleanBody); len(m) > 1 {
		title = strings.TrimSpace(html.UnescapeString(m[1]))
	} else if m := d49HtmlTitleRe.FindStringSubmatch(cleanBody); len(m) > 1 {
		title = strings.TrimSpace(html.UnescapeString(m[1]))
	}
	title = strings.TrimSpace(d49TitleSuffixRe.ReplaceAllString(title, ""))
	if title == "" {
		title = "Desi49 Video"
	}

	// 2. Thumbnail Extraction
	thumb := ""
	if m := d49PosterImageRe.FindStringSubmatch(cleanBody); len(m) > 1 {
		thumb = m[1]
	} else if m := d49OgImgRe.FindStringSubmatch(cleanBody); len(m) > 1 {
		thumb = m[1]
	}

	// 3. Media Stream URL Detection
	streamURL := ""

	// Check 0: <meta itemprop="contentURL" content="..."> (Direct High-Definition MP4)
	if m := d49MetaContentURLRe.FindStringSubmatch(cleanBody); len(m) > 1 {
		cand := m[1]
		if !strings.Contains(cand, "/ads/") && !strings.Contains(cand, "trailer") {
			streamURL = cand
		}
	}

	// Check A: <source src="...video.mp4">
	if streamURL == "" {
		if m := d49SourceTagRe.FindStringSubmatch(cleanBody); len(m) > 1 {
			cand := m[1]
			if !strings.Contains(cand, "/ads/") && !strings.Contains(cand, "trailer") {
				streamURL = cand
			}
		}
	}

	// Check B: <video src="...video.mp4">
	if streamURL == "" {
		if m := d49VideoTagRe.FindStringSubmatch(cleanBody); len(m) > 1 {
			cand := m[1]
			if !strings.Contains(cand, "/ads/") && !strings.Contains(cand, "trailer") {
				streamURL = cand
			}
		}
	}

	// Check C: pvtcdn URL anywhere in document
	if streamURL == "" {
		if m := d49PvtCdnDirectRe.FindString(cleanBody); m != "" {
			streamURL = m
		}
	}

	// Check D: Generic mp4/m3u8 URL in document
	if streamURL == "" {
		for _, m := range d49GenericMediaRe.FindAllString(cleanBody, 10) {
			if !strings.Contains(m, "preview") && !strings.Contains(m, "trailer") && !strings.Contains(m, "/ads/") {
				streamURL = m
				break
			}
		}
	}

	if streamURL == "" {
		return nil, fmt.Errorf("no media stream found on Desi49 page")
	}

	format := "mp4"
	if strings.Contains(strings.ToLower(streamURL), ".m3u8") {
		format = "m3u8"
	}

	reqHeaders := map[string]string{
		"Referer":    "https://www.desi49.nl/",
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
		Headers:      reqHeaders,
		NeedsProxy:   true, // Required because pvtcdn rejects direct requests missing Referer
		Message:      "Extracted via High-Speed Desi49 Engine ⚡",
	}, nil
}
