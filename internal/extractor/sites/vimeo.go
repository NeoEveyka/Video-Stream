package sites

import (
	"context"
	"encoding/json"
	"fmt"
	"regexp"
	"sort"
	"strings"
	"url-video-stream-server/internal/httpx"
	"url-video-stream-server/internal/models"
)

var (
	// Precompiled Vimeo regexes
	vimIdRe = regexp.MustCompile(`vimeo\.com/(?:video/)?([0-9]+)`)
)

type VimeoExtractor struct{}

func NewVimeoExtractor() *VimeoExtractor {
	return &VimeoExtractor{}
}

func (e *VimeoExtractor) Name() string {
	return "vimeo"
}

func (e *VimeoExtractor) Domains() []string {
	return []string{"vimeo.com", "player.vimeo.com"}
}

func (e *VimeoExtractor) IsMatch(rawURL string) bool {
	return strings.Contains(strings.ToLower(rawURL), "vimeo.com")
}

func (e *VimeoExtractor) Extract(ctx context.Context, rawURL string) (*models.ExtractResponse, error) {
	match := vimIdRe.FindStringSubmatch(rawURL)
	if len(match) < 2 {
		return nil, fmt.Errorf("could not parse Vimeo video ID")
	}
	videoID := match[1]

	configURL := fmt.Sprintf("https://player.vimeo.com/video/%s/config", videoID)
	headers := map[string]string{
		"Referer": rawURL,
	}

	bodyBytes, code, err := httpx.DefaultClient.FastGet(ctx, configURL, headers, 512*1024)
	if err != nil || code != 200 {
		return nil, fmt.Errorf("vimeo config failed: %v (code: %d)", err, code)
	}

	var data map[string]interface{}
	if err := json.Unmarshal(bodyBytes, &data); err != nil {
		return nil, err
	}

	title := "Vimeo Video"
	thumb := ""
	if video, ok := data["video"].(map[string]interface{}); ok {
		if t, ok := video["title"].(string); ok {
			title = t
		}
		if thumbs, ok := video["thumbs"].(map[string]interface{}); ok {
			for _, size := range []string{"base", "640", "960", "1280"} {
				if u, ok := thumbs[size].(string); ok && u != "" {
					thumb = u
				}
			}
		}
	}

	qualities := make(map[string]string)
	streamURL := ""
	format := "mp4"

	if request, ok := data["request"].(map[string]interface{}); ok {
		if files, ok := request["files"].(map[string]interface{}); ok {
			// HLS
			if hls, ok := files["hls"].(map[string]interface{}); ok {
				if defaultCDN, ok := hls["default_cdn"].(string); ok {
					if cdns, ok := hls["cdns"].(map[string]interface{}); ok {
						if cdnData, ok := cdns[defaultCDN].(map[string]interface{}); ok {
							if u, ok := cdnData["url"].(string); ok {
								streamURL = u
								format = "m3u8"
							}
						}
					}
				}
			}

			// Progressive MP4
			if progressive, ok := files["progressive"].([]interface{}); ok {
				type progItem struct {
					url     string
					quality string
					width   int
				}
				var items []progItem
				for _, p := range progressive {
					if pm, ok := p.(map[string]interface{}); ok {
						u, _ := pm["url"].(string)
						q, _ := pm["quality"].(string)
						w, _ := pm["width"].(float64)
						if u != "" {
							items = append(items, progItem{url: u, quality: q, width: int(w)})
							qualities[q] = u
						}
					}
				}

				if streamURL == "" && len(items) > 0 {
					sort.Slice(items, func(i, j int) bool {
						return items[i].width > items[j].width
					})
					streamURL = items[0].url
					format = "mp4"
				}
			}
		}
	}

	if streamURL == "" {
		return nil, fmt.Errorf("no playable stream found for Vimeo video %s", videoID)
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
			"Referer": "https://vimeo.com/",
		},
		NeedsProxy: false,
		Message:    "Vimeo stream extracted in hyper-speed 🚀",
	}, nil
}
