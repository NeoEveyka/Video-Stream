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
	tpVideoIDRe = regexp.MustCompile(`/video/(\d+)`)
)

type TikPornExtractor struct {
	client *httpx.Client
}

func NewTikPornExtractor() *TikPornExtractor {
	return &TikPornExtractor{
		client: httpx.DefaultClient,
	}
}

func (e *TikPornExtractor) Name() string {
	return "tikporn"
}

func (e *TikPornExtractor) Domains() []string {
	return []string{"tik.porn", "www.tik.porn"}
}

func (e *TikPornExtractor) IsMatch(rawURL string) bool {
	lower := strings.ToLower(rawURL)
	return strings.Contains(lower, "tik.porn")
}

func (e *TikPornExtractor) Extract(ctx context.Context, rawURL string) (*models.ExtractResponse, error) {
	match := tpVideoIDRe.FindStringSubmatch(rawURL)
	if len(match) < 2 {
		return nil, fmt.Errorf("invalid tikporn video url: missing video id")
	}
	videoID := match[1]

	headers := map[string]string{
		"User-Agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/130.0.0.0 Safari/537.36",
		"Referer":    "https://tik.porn/",
		"Accept":     "text/html,application/xhtml+xml,application/json,*/*",
	}

	pageURL := fmt.Sprintf("https://tik.porn/video/%s", videoID)

	// Direct fetch first with Referer
	bodyBytes, code, err := e.client.FastGet(ctx, pageURL, headers, 4*1024*1024)
	if err != nil || code >= 400 || len(bodyBytes) == 0 {
		workerURL := fmt.Sprintf("%s%s&referer=%s", config.CFWorkerProxyBase, url.QueryEscape(pageURL), url.QueryEscape("https://tik.porn/"))
		bodyBytes, code, err = e.client.FastGet(ctx, workerURL, headers, 4*1024*1024)
	}

	if err != nil || code >= 400 || len(bodyBytes) == 0 {
		return nil, fmt.Errorf("failed to fetch tikporn page: %v (code: %d)", err, code)
	}

	htmlContent := string(bodyBytes)
	scriptRe := regexp.MustCompile(`(?s)<script id="__NEXT_DATA__"[^>]*>(.*?)</script>`)
	scriptMatch := scriptRe.FindStringSubmatch(htmlContent)
	if len(scriptMatch) < 2 {
		return nil, fmt.Errorf("tikporn __NEXT_DATA__ payload not found")
	}

	var root map[string]interface{}
	if err := json.Unmarshal([]byte(scriptMatch[1]), &root); err != nil {
		return nil, fmt.Errorf("failed to parse tikporn JSON: %w", err)
	}

	pageProps, _ := root["props"].(map[string]interface{})["pageProps"].(map[string]interface{})
	if pageProps == nil {
		return nil, fmt.Errorf("missing pageProps in tikporn payload")
	}

	videoObj, _ := pageProps["firstVideo"].(map[string]interface{})
	if videoObj == nil {
		videoObj, _ = pageProps["video"].(map[string]interface{})
	}
	if videoObj == nil {
		if listItems, ok := pageProps["initialListItems"].(map[string]interface{}); ok {
			if data, ok := listItems["data"].([]interface{}); ok && len(data) > 0 {
				videoObj, _ = data[0].(map[string]interface{})
			}
		}
	}

	title := fmt.Sprintf("TikPorn Reel #%s", videoID)
	if meta, ok := videoObj["metadata"].(map[string]interface{}); ok {
		if t, ok := meta["title"].(string); ok && t != "" {
			title = t
		}
	}

	poster := ""
	if p, ok := videoObj["poster"].(string); ok {
		poster = p
	} else if p, ok := videoObj["poster_url"].(string); ok {
		poster = p
	}

	duration := 0
	if d, ok := videoObj["duration"].(float64); ok {
		duration = int(d)
	}

	qualities := make(map[string]string)
	var playableURL string
	var format string = "mp4"

	if srcObj, ok := videoObj["source"].(map[string]interface{}); ok {
		if s, ok := srcObj["src"].(string); ok && s != "" {
			playableURL = s
			qualities["Auto"] = s
		}
	}

	if sources, ok := videoObj["sources"].([]interface{}); ok {
		for _, s := range sources {
			if sMap, ok := s.(map[string]interface{}); ok {
				sURL, _ := sMap["src"].(string)
				sType, _ := sMap["type"].(string)
				if sURL == "" {
					continue
				}
				if strings.Contains(sType, "mpegURL") || strings.Contains(sURL, ".m3u8") {
					qualities["HLS Master"] = sURL
					if playableURL == "" {
						playableURL = sURL
						format = "m3u8"
					}
				} else if strings.Contains(sURL, ".mp4") {
					qualities["Direct MP4"] = sURL
					if playableURL == "" {
						playableURL = sURL
						format = "mp4"
					}
				}
			}
		}
	}

	if playableURL == "" {
		return nil, fmt.Errorf("no playable stream found for tikporn video %s", videoID)
	}

	return &models.ExtractResponse{
		Success:      true,
		OriginalURL:  rawURL,
		PlayableURL:  playableURL,
		Format:       format,
		Title:        title,
		ThumbnailURL: poster,
		Duration:     fmt.Sprintf("%d", duration),
		Qualities:    qualities,
		Headers: map[string]string{
			"User-Agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/130.0.0.0 Safari/537.36",
			"Referer":    "https://tik.porn/",
		},
	}, nil
}
