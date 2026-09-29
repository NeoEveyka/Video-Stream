package sites

import (
	"context"
	"encoding/json"
	"fmt"
	"net/url"
	"regexp"
	"strings"
	"url-video-stream-server/internal/config"
	"url-video-stream-server/internal/httpx"
	"url-video-stream-server/internal/models"
)

var (
	// Precompiled Terabox regex patterns
	tbOgTitleRe = regexp.MustCompile(`property="og:title"\s+content="([^"]+)"`)
	tbOgImgRe   = regexp.MustCompile(`property="og:image"\s+content="([^"]+)"`)
	tbInitRe    = regexp.MustCompile(`window\.__INITIAL_DATA__\s*=\s*(\{.*?\});`)
	tbDlinkRe   = regexp.MustCompile(`"dlink"\s*:\s*"([^"]+)"`)
)

type TeraboxExtractor struct {
	cfg *config.Config
}

func NewTeraboxExtractor(cfg *config.Config) *TeraboxExtractor {
	return &TeraboxExtractor{cfg: cfg}
}

func (e *TeraboxExtractor) Name() string {
	return "terabox"
}

func (e *TeraboxExtractor) Domains() []string {
	return []string{"terabox.com", "1024tera.com", "teraboxapp.com", "mirrobox.com", "terabox.app"}
}

func (e *TeraboxExtractor) IsMatch(rawURL string) bool {
	lower := strings.ToLower(rawURL)
	return strings.Contains(lower, "terabox") ||
		strings.Contains(lower, "1024tera") ||
		strings.Contains(lower, "teraboxapp") ||
		strings.Contains(lower, "mirrobox")
}

func (e *TeraboxExtractor) Extract(ctx context.Context, rawURL string) (*models.ExtractResponse, error) {
	headers := map[string]string{}
	if e.cfg.TeraboxNDUS != "" {
		headers["Cookie"] = fmt.Sprintf("ndus=%s", e.cfg.TeraboxNDUS)
	}

	bodyBytes, code, err := httpx.DefaultClient.FastGet(ctx, rawURL, headers, 256*1024)
	if err != nil || code != 200 {
		return nil, fmt.Errorf("failed to fetch terabox page: %v (code: %d)", err, code)
	}
	body := string(bodyBytes)

	title := "Terabox Video"
	if match := tbOgTitleRe.FindStringSubmatch(body); len(match) > 1 {
		title = match[1]
	}

	thumb := ""
	if match := tbOgImgRe.FindStringSubmatch(body); len(match) > 1 {
		thumb = match[1]
	}

	streamURL := ""
	format := "mp4"

	// 1. Check window.__INITIAL_DATA__ or json config blocks
	if match := tbInitRe.FindStringSubmatch(body); len(match) > 1 {
		var initData map[string]interface{}
		if err := json.Unmarshal([]byte(match[1]), &initData); err == nil {
			if list, ok := initData["list"].([]interface{}); ok && len(list) > 0 {
				if item, ok := list[0].(map[string]interface{}); ok {
					if dlink, ok := item["dlink"].(string); ok && dlink != "" {
						streamURL = dlink
					}
					if serverFilename, ok := item["server_filename"].(string); ok && serverFilename != "" {
						title = serverFilename
					}
					if thumbs, ok := item["thumbs"].(map[string]interface{}); ok {
						if url3, ok := thumbs["url3"].(string); ok {
							thumb = url3
						}
					}
				}
			}
		}
	}

	// 2. Direct regex search for download/streaming link
	if streamURL == "" {
		if match := tbDlinkRe.FindStringSubmatch(body); len(match) > 1 {
			streamURL = strings.ReplaceAll(match[1], `\/`, `/`)
		}
	}

	// 3. Fallback
	if streamURL == "" {
		return &models.ExtractResponse{
			Success:     false,
			OriginalURL: rawURL,
			Title:       title,
			Message:     "Direct Terabox stream not found. A valid NDUS cookie may be required.",
		}, fmt.Errorf("stream not found")
	}

	if strings.Contains(streamURL, ".m3u8") {
		format = "m3u8"
	}

	parsed, pErr := url.Parse(rawURL)
	referer := "https://www.terabox.com/"
	if pErr == nil && parsed.Host != "" {
		referer = fmt.Sprintf("https://%s/", parsed.Host)
	}

	return &models.ExtractResponse{
		Success:      true,
		OriginalURL:  rawURL,
		PlayableURL:  streamURL,
		Format:       format,
		Title:        title,
		ThumbnailURL: thumb,
		Category:     "Cloud Storage",
		Headers: map[string]string{
			"Referer": referer,
		},
		NeedsProxy: true,
		Message:    "Terabox stream extracted in hyper-speed 🚀",
	}, nil
}
