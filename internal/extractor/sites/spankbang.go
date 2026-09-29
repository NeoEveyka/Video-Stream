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
	// Precompiled Spankbang regexes
	sbOgTitleRe     = regexp.MustCompile(`property="og:title"\s+content="([^"]+)"`)
	sbTitleSuffixRe = regexp.MustCompile(`\s*[-|–]\s*SpankBang.*$`)
	sbOgImgRe       = regexp.MustCompile(`property="og:image"\s+content="([^"]+)"`)
	sbStreamRe      = regexp.MustCompile(`(?:stream_url|data-stream-url)\s*[:=]\s*["']([^"']+)["']`)
	sbM3u8Re        = regexp.MustCompile(`https?://[^"'\s<>]+\.m3u8[^"'\s<>]*`)
	sbMp4Re         = regexp.MustCompile(`https?://[^"'\s<>]+\.mp4[^"'\s<>]*`)
)

type SpankbangExtractor struct{}

func NewSpankbangExtractor() *SpankbangExtractor {
	return &SpankbangExtractor{}
}

func (e *SpankbangExtractor) Name() string {
	return "spankbang"
}

func (e *SpankbangExtractor) Domains() []string {
	return []string{"spankbang.com"}
}

func (e *SpankbangExtractor) IsMatch(rawURL string) bool {
	return strings.Contains(strings.ToLower(rawURL), "spankbang.com")
}

func (e *SpankbangExtractor) Extract(ctx context.Context, rawURL string) (*models.ExtractResponse, error) {
	headers := map[string]string{
		"Cookie": "age_verified=1; sb_session=1",
	}

	bodyBytes, code, err := httpx.DefaultClient.FastGet(ctx, rawURL, headers, 256*1024)
	if err != nil || code != 200 {
		return nil, fmt.Errorf("failed to fetch spankbang page: %v (code: %d)", err, code)
	}
	body := string(bodyBytes)

	title := "Spankbang Video"
	if match := sbOgTitleRe.FindStringSubmatch(body); len(match) > 1 {
		title = match[1]
	}
	title = strings.TrimSpace(sbTitleSuffixRe.ReplaceAllString(title, ""))

	thumb := ""
	if match := sbOgImgRe.FindStringSubmatch(body); len(match) > 1 {
		thumb = match[1]
	}

	streamURL := ""
	format := "mp4"

	// 1. stream_key or stream_url in script
	if match := sbStreamRe.FindStringSubmatch(body); len(match) > 1 {
		streamURL = match[1]
		if strings.Contains(streamURL, ".m3u8") {
			format = "m3u8"
		}
	}

	// 2. Fallback search for .m3u8 or .mp4
	if streamURL == "" {
		if match := sbM3u8Re.FindString(body); match != "" {
			streamURL = match
			format = "m3u8"
		}
	}
	if streamURL == "" {
		if match := sbMp4Re.FindString(body); match != "" {
			streamURL = match
			format = "mp4"
		}
	}

	if streamURL == "" {
		return &models.ExtractResponse{
			Success:     false,
			OriginalURL: rawURL,
			Title:       title,
			Message:     "No playable stream found in Spankbang page.",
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
			"Referer": "https://spankbang.com/",
		},
		NeedsProxy: true,
		Message:    "Spankbang stream extracted in hyper-speed 🚀",
	}, nil
}
