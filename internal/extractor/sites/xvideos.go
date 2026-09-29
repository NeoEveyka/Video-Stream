package sites

import (
	"context"
	"fmt"
	"regexp"
	"strings"
	"url-video-stream-server/internal/httpx"
	"url-video-stream-server/internal/models"
)

var (
	// Precompiled XVideos regexes
	xvOgTitleRe     = regexp.MustCompile(`property="og:title"\s+content="([^"]+)"`)
	xvTitleRe       = regexp.MustCompile(`<title[^>]*>(.*?)</title>`)
	xvTitleSuffixRe = regexp.MustCompile(`\s*[-–|]\s*XVIDEOS.*$`)
	xvOgImgRe       = regexp.MustCompile(`property="og:image"\s+content="([^"]+)"`)
	xvHlsRe         = regexp.MustCompile(`html5player\.setVideoHLS\('([^']+)'\)`)
	xvMp4HighRe     = regexp.MustCompile(`html5player\.setVideoUrlHigh\('([^']+)'\)`)
	xvMp4LowRe      = regexp.MustCompile(`html5player\.setVideoUrlLow\('([^']+)'\)`)
	xvUrlRe         = regexp.MustCompile(`https?://[^"'\s<>]+\.(?:mp4|m3u8)[^"'\s<>]*`)
)

type XVideosExtractor struct{}

func NewXVideosExtractor() *XVideosExtractor {
	return &XVideosExtractor{}
}

func (e *XVideosExtractor) Name() string {
	return "xvideos"
}

func (e *XVideosExtractor) Domains() []string {
	return []string{"xvideos.com", "xnxx.com"}
}

func (e *XVideosExtractor) IsMatch(rawURL string) bool {
	lower := strings.ToLower(rawURL)
	return strings.Contains(lower, "xvideos.com") || strings.Contains(lower, "xnxx.com")
}

func (e *XVideosExtractor) Extract(ctx context.Context, rawURL string) (*models.ExtractResponse, error) {
	headers := map[string]string{
		"Cookie": "platform=pc; ageVerified=1",
	}

	bodyBytes, code, err := httpx.DefaultClient.FastGet(ctx, rawURL, headers, 256*1024)
	if err != nil || code != 200 {
		return nil, fmt.Errorf("failed to fetch xvideos page: %v (code: %d)", err, code)
	}
	body := string(bodyBytes)

	// Extract Title
	title := ""
	if match := xvOgTitleRe.FindStringSubmatch(body); len(match) > 1 {
		title = match[1]
	} else if match := xvTitleRe.FindStringSubmatch(body); len(match) > 1 {
		title = match[1]
	}
	title = strings.TrimSpace(xvTitleSuffixRe.ReplaceAllString(title, ""))

	// Extract Thumbnail
	thumb := ""
	if match := xvOgImgRe.FindStringSubmatch(body); len(match) > 1 {
		thumb = match[1]
	}

	// Extract Stream URL & Duration
	streamURL := ""
	format := "mp4"

	// 1. High-quality HLS stream
	if match := xvHlsRe.FindStringSubmatch(body); len(match) > 1 {
		streamURL = match[1]
		format = "m3u8"
	}

	// 2. High-quality MP4 fallback
	if streamURL == "" {
		if match := xvMp4HighRe.FindStringSubmatch(body); len(match) > 1 {
			streamURL = match[1]
			format = "mp4"
		}
	}

	// 3. Low-quality MP4 fallback
	if streamURL == "" {
		if match := xvMp4LowRe.FindStringSubmatch(body); len(match) > 1 {
			streamURL = match[1]
			format = "mp4"
		}
	}

	// 4. Regex search in scripts
	if streamURL == "" {
		matches := xvUrlRe.FindAllString(body, -1)
		for _, m := range matches {
			if strings.Contains(m, "video-hls") || strings.Contains(m, ".m3u8") {
				streamURL = m
				format = "m3u8"
				break
			}
			if strings.Contains(m, "cdn") && streamURL == "" {
				streamURL = m
			}
		}
	}

	if streamURL == "" {
		return &models.ExtractResponse{
			Success:     false,
			OriginalURL: rawURL,
			Title:       title,
			Message:     "No playable stream found in XVideos page.",
		}, fmt.Errorf("stream not found")
	}

	streamURL = strings.ReplaceAll(streamURL, `\/`, `/`)
	thumb = strings.ReplaceAll(thumb, `\/`, `/`)

	return &models.ExtractResponse{
		Success:      true,
		OriginalURL:  rawURL,
		PlayableURL:  streamURL,
		Format:       format,
		Title:        title,
		ThumbnailURL: thumb,
		Category:     "18+ / Adult",
		Headers: map[string]string{
			"Referer": "https://www.xvideos.com/",
		},
		NeedsProxy: true,
		Message:    "XVideos stream extracted in hyper-speed 🚀",
	}, nil
}
