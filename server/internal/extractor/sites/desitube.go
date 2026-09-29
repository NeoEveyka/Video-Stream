package sites

import (
	"context"
	"encoding/base64"
	"fmt"
	"html"
	"net/url"
	"regexp"
	"strings"
	"url-video-stream-server/internal/httpx"
	"url-video-stream-server/internal/models"
)

var (
	// Precompiled DesiTube regex patterns
	dtDataTitleRe    = regexp.MustCompile(`data-title=["']([^"']+)["']`)
	dtOgTitleRe      = regexp.MustCompile(`property="og:title"\s+content="([^"]+)"`)
	dtHtmlTitleRe    = regexp.MustCompile(`<title[^>]*>(.*?)</title>`)
	dtMetaThumbRe    = regexp.MustCompile(`(?i)<meta\s+[^>]*itemprop=["']thumbnailUrl["'][^>]*content=["']([^"']+)["']|<meta\s+[^>]*content=["']([^"']+)["'][^>]*itemprop=["']thumbnailUrl["']`)
	dtPosterRe       = regexp.MustCompile(`data-poster=["']([^"']+)["']`)
	dtOgImgRe        = regexp.MustCompile(`property="og:image"\s+content="([^"]+)"`)
	dtMetaContentRe  = regexp.MustCompile(`(?i)<meta\s+[^>]*itemprop=["']contentUrl["'][^>]*content=["']([^"']+)["']|<meta\s+[^>]*content=["']([^"']+)["'][^>]*itemprop=["']contentUrl["']`)
	dtDataSourcesRe  = regexp.MustCompile(`data-sources=["'](?:\[&quot;|\[")([^"&]+)(?:&quot;\]|"\])["']`)
	dtCleanTubeRe    = regexp.MustCompile(`player-x\.php\?q=([A-Za-z0-9+/=]+)`)
	dtSrcCleanTubeRe = regexp.MustCompile(`src=[\"\']([^\"\']+\.(?:mp4|m3u8)[^\"\']*)[\"\']`)
	dtSourceRe       = regexp.MustCompile(`<(?:video|source)[^>]+(?:src|data-src)=["']([^"']+\.(?:mp4|m3u8)[^"']*)["']`)
	dtSchemaRe       = regexp.MustCompile(`"(?:contentUrl|streamUrl|videoUrl)"\s*:\s*"([^"]+)"`)
	dtMediaRe        = regexp.MustCompile(`https?://[^\s"'<>\\]+\.(?:mp4|m3u8)(?:\?[^\s"'<>\\]*)?`)
)

type DesiTubeExtractor struct{}

func NewDesiTubeExtractor() *DesiTubeExtractor {
	return &DesiTubeExtractor{}
}

func (e *DesiTubeExtractor) Name() string {
	return "desitube"
}

func (e *DesiTubeExtractor) Domains() []string {
	return []string{
		"mykamababa.com",
		"kamababa.cam",
		"kamababa.com",
		"kamababa1.com",
		"desiuncut.net",
		"xpapa.xyz",
	}
}

func (e *DesiTubeExtractor) IsMatch(rawURL string) bool {
	lower := strings.ToLower(rawURL)
	for _, d := range e.Domains() {
		if strings.Contains(lower, d) {
			return true
		}
	}
	return false
}

func (e *DesiTubeExtractor) Extract(ctx context.Context, rawURL string) (*models.ExtractResponse, error) {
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
		return nil, fmt.Errorf("failed to fetch desi tube page: %v (code: %d)", err, code)
	}
	body := string(bodyBytes)

	cleanBody := strings.ReplaceAll(body, `\/`, `/`)
	cleanBody = strings.ReplaceAll(cleanBody, `&amp;`, `&`)

	// 1. Title
	title := ""
	if m := dtDataTitleRe.FindStringSubmatch(cleanBody); len(m) > 1 {
		title = strings.TrimSpace(html.UnescapeString(m[1]))
	} else if m := dtOgTitleRe.FindStringSubmatch(cleanBody); len(m) > 1 {
		title = strings.TrimSpace(html.UnescapeString(m[1]))
	} else if m := dtHtmlTitleRe.FindStringSubmatch(cleanBody); len(m) > 1 {
		title = strings.TrimSpace(html.UnescapeString(m[1]))
	}
	if title == "" {
		title = parsed.Host
	}

	// 2. Thumbnail
	thumb := ""
	if m := dtMetaThumbRe.FindStringSubmatch(cleanBody); len(m) > 1 {
		thumb = m[1]
		if thumb == "" && len(m) > 2 {
			thumb = m[2]
		}
	}
	if thumb == "" {
		if m := dtPosterRe.FindStringSubmatch(cleanBody); len(m) > 1 {
			thumb = m[1]
		} else if m := dtOgImgRe.FindStringSubmatch(cleanBody); len(m) > 1 {
			thumb = m[1]
		}
	}
	thumb = cleanKvsUrl(thumb, parsed)

	// 3. Media Stream URL Detection
	streamURL := ""

	// Check A: <meta itemprop="contentUrl" or "contentURL" ...>
	if m := dtMetaContentRe.FindStringSubmatch(cleanBody); len(m) > 1 {
		cand := m[1]
		if cand == "" && len(m) > 2 {
			cand = m[2]
		}
		if cand != "" && !strings.Contains(cand, "/embed/") {
			streamURL = cand
		}
	}

	// Check B: data-sources="[&quot;https://...&quot;]"
	if streamURL == "" {
		if m := dtDataSourcesRe.FindStringSubmatch(cleanBody); len(m) > 1 {
			streamURL = m[1]
		}
	}

	// Check C: clean-tube-player base64 iframe
	if streamURL == "" {
		if m := dtCleanTubeRe.FindStringSubmatch(cleanBody); len(m) > 1 {
			if decoded, decErr := base64.StdEncoding.DecodeString(m[1]); decErr == nil {
				decStr := string(decoded)
				if sm := dtSrcCleanTubeRe.FindStringSubmatch(decStr); len(sm) > 1 {
					streamURL = sm[1]
				}
			}
		}
	}

	// Check D: HTML5 video or source tag
	if streamURL == "" {
		for _, m := range dtSourceRe.FindAllStringSubmatch(cleanBody, 5) {
			cand := m[1]
			if cand != "" && !strings.Contains(cand, "/ads/") && !strings.Contains(cand, "trailer") {
				streamURL = cand
				break
			}
		}
	}

	// Check E: schema.org JSON contentUrl
	if streamURL == "" {
		if m := dtSchemaRe.FindStringSubmatch(cleanBody); len(m) > 1 {
			cand := m[1]
			if !strings.Contains(cand, "/embed/") {
				streamURL = cand
			}
		}
	}

	// Check F: direct regex fallback
	if streamURL == "" {
		for _, m := range dtMediaRe.FindAllString(cleanBody, 5) {
			if !strings.Contains(m, "preview") && !strings.Contains(m, "trailer") {
				streamURL = m
				break
			}
		}
	}

	if streamURL == "" {
		return nil, fmt.Errorf("no media stream found on page")
	}

	streamURL = cleanKvsUrl(streamURL, parsed)

	format := "mp4"
	if strings.Contains(strings.ToLower(streamURL), ".m3u8") {
		format = "m3u8"
	}

	reqHeaders := map[string]string{
		"Referer":    rawURL,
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
		Message:      "Extracted via High-Speed DesiTube Engine ⚡",
	}, nil
}
