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
	// Precompiled MkvFun regexes
	mfOgTitleRe = regexp.MustCompile(`property="og:title"\s+content="([^"]+)"`)
	mfOgImgRe   = regexp.MustCompile(`property="og:image"\s+content="([^"]+)"`)
	mfHlsRe     = regexp.MustCompile(`"hlsManifestUrl"\s*:\s*"([^"]+)"`)
	mfMp4Re     = regexp.MustCompile(`https?://[^"'\s<>]+\.mp4[^"'\s<>]*`)
)

type MkvFunExtractor struct{}

func NewMkvFunExtractor() *MkvFunExtractor {
	return &MkvFunExtractor{}
}

func (e *MkvFunExtractor) Name() string {
	return "mkvfun"
}

func (e *MkvFunExtractor) Domains() []string {
	return []string{"mkvfun.com", "ok.ru"}
}

func (e *MkvFunExtractor) IsMatch(rawURL string) bool {
	lower := strings.ToLower(rawURL)
	return strings.Contains(lower, "mkvfun") ||
		strings.Contains(lower, "ok.ru/video") ||
		strings.Contains(lower, "ok.ru/videoembed")
}

func (e *MkvFunExtractor) Extract(ctx context.Context, rawURL string) (*models.ExtractResponse, error) {
	headers := map[string]string{
		"Referer": "https://ok.ru/",
	}

	bodyBytes, code, err := httpx.DefaultClient.FastGet(ctx, rawURL, headers, 256*1024)
	if err != nil || code != 200 {
		return nil, fmt.Errorf("failed to fetch mkvfun/ok.ru page: %v (code: %d)", err, code)
	}
	body := string(bodyBytes)

	title := "Movie Stream"
	if match := mfOgTitleRe.FindStringSubmatch(body); len(match) > 1 {
		title = match[1]
	}

	thumb := ""
	if match := mfOgImgRe.FindStringSubmatch(body); len(match) > 1 {
		thumb = match[1]
	}

	streamURL := ""
	format := "mp4"

	// 1. ok.ru hlsManifestUrl
	if match := mfHlsRe.FindStringSubmatch(body); len(match) > 1 {
		streamURL = strings.ReplaceAll(match[1], `\\u0026`, `&`)
		streamURL = strings.ReplaceAll(streamURL, `\/`, `/`)
		format = "m3u8"
	}

	// 2. Direct MP4 links
	if streamURL == "" {
		if match := mfMp4Re.FindString(body); match != "" {
			streamURL = match
			format = "mp4"
		}
	}

	if streamURL == "" {
		return &models.ExtractResponse{
			Success:     false,
			OriginalURL: rawURL,
			Title:       title,
			Message:     "No playable stream found for MkvFun/OK.ru.",
		}, fmt.Errorf("stream not found")
	}

	return &models.ExtractResponse{
		Success:      true,
		OriginalURL:  rawURL,
		PlayableURL:  streamURL,
		Format:       format,
		Title:        title,
		ThumbnailURL: thumb,
		Category:     "Movie",
		Headers: map[string]string{
			"Referer": "https://ok.ru/",
		},
		NeedsProxy: true,
		Message:    "MkvFun/OK.ru stream extracted in hyper-speed 🚀",
	}, nil
}
