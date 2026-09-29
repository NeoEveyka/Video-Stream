package sites

import (
	"context"
	"encoding/json"
	"fmt"
	"regexp"
	"strings"
	"url-video-stream-server/internal/httpx"
	"url-video-stream-server/internal/models"
)

var (
	// Precompiled Dailymotion regexes
	dmVideoIdRe = regexp.MustCompile(`dailymotion\.com/video/([a-zA-Z0-9]+)`)
)

type DailymotionExtractor struct{}

func NewDailymotionExtractor() *DailymotionExtractor {
	return &DailymotionExtractor{}
}

func (e *DailymotionExtractor) Name() string {
	return "dailymotion"
}

func (e *DailymotionExtractor) Domains() []string {
	return []string{"dailymotion.com", "dai.ly"}
}

func (e *DailymotionExtractor) IsMatch(rawURL string) bool {
	lower := strings.ToLower(rawURL)
	return strings.Contains(lower, "dailymotion.com") || strings.Contains(lower, "dai.ly")
}

func (e *DailymotionExtractor) Extract(ctx context.Context, rawURL string) (*models.ExtractResponse, error) {
	var videoID string
	if strings.Contains(rawURL, "dai.ly/") {
		parts := strings.Split(rawURL, "dai.ly/")
		if len(parts) > 1 {
			videoID = strings.Split(parts[1], "?")[0]
		}
	} else {
		match := dmVideoIdRe.FindStringSubmatch(rawURL)
		if len(match) > 1 {
			videoID = match[1]
		}
	}

	if videoID == "" {
		return nil, fmt.Errorf("could not extract Dailymotion video ID")
	}

	metadataURL := fmt.Sprintf("https://www.dailymotion.com/player/metadata/video/%s", videoID)
	bodyBytes, code, err := httpx.DefaultClient.FastGet(ctx, metadataURL, nil, 256*1024)
	if err != nil || code != 200 {
		return nil, fmt.Errorf("dailymotion metadata fetch failed: %v (code: %d)", err, code)
	}

	var data map[string]interface{}
	if err := json.Unmarshal(bodyBytes, &data); err != nil {
		return nil, err
	}

	title := "Dailymotion Video"
	if t, ok := data["title"].(string); ok && t != "" {
		title = t
	}

	thumb := ""
	if posters, ok := data["posters"].(map[string]interface{}); ok {
		for _, size := range []string{"1080", "720", "480", "360", "240", "60"} {
			if u, ok := posters[size].(string); ok && u != "" {
				thumb = u
				break
			}
		}
	}

	streamURL := ""
	format := "m3u8"
	qualities := make(map[string]string)

	if qualitiesObj, ok := data["qualities"].(map[string]interface{}); ok {
		if autoQual, ok := qualitiesObj["auto"].([]interface{}); ok && len(autoQual) > 0 {
			if item, ok := autoQual[0].(map[string]interface{}); ok {
				if u, ok := item["url"].(string); ok {
					streamURL = u
				}
			}
		}
	}

	if streamURL == "" {
		return nil, fmt.Errorf("no playable stream found for Dailymotion video %s", videoID)
	}

	return &models.ExtractResponse{
		Success:      true,
		OriginalURL:  rawURL,
		PlayableURL:  streamURL,
		Format:       format,
		Title:        title,
		ThumbnailURL: thumb,
		Qualities:    qualities,
		Category:     "Video",
		Headers: map[string]string{
			"Referer": "https://www.dailymotion.com/",
		},
		NeedsProxy: false,
		Message:    "Dailymotion stream extracted in hyper-speed 🚀",
	}, nil
}
