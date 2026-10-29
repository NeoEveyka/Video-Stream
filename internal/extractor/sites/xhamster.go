package sites

import (
	"context"
	"encoding/json"
	"fmt"
	"net/url"
	"regexp"
	"strconv"
	"strings"
	"time"
	"url-video-stream-server/internal/httpx"
	"url-video-stream-server/internal/models"
)

var (
	// Precompiled XHamster regexes
	xhOgTitleRe     = regexp.MustCompile(`property="og:title"\s+content="([^"]+)"`)
	xhTitleRe       = regexp.MustCompile(`<title[^>]*>(.*?)</title>`)
	xhTitleSuffixRe = regexp.MustCompile(`\s*[-|–|\|]\s*(?:xHamster|Free Porn).*$`)
	xhOgImgRe       = regexp.MustCompile(`property="og:image"\s+content="([^"]+)"`)
	xhM3u8Re        = regexp.MustCompile(`https?://[^"'\s<>\\]+\.m3u8[^"'\s<>\\]*`)
	xhInitialsRe    = regexp.MustCompile(`window\.initials\s*=\s*(\{.*?\});`)
	xhMp4Re         = regexp.MustCompile(`https?://[^\s"'<>\\]+\.xhcdn\.com/[^\s"'<>\\]+\.mp4[^\s"'<>\\]*`)
)

type XHamsterExtractor struct{}

func NewXHamsterExtractor() *XHamsterExtractor {
	return &XHamsterExtractor{}
}

func (e *XHamsterExtractor) Name() string {
	return "xhamster"
}

func (e *XHamsterExtractor) Domains() []string {
	return []string{"xhamster.com", "xhwide.com", "xhopen.com", "xhvid.com", "xhamster.desi"}
}

func (e *XHamsterExtractor) IsMatch(rawURL string) bool {
	lower := strings.ToLower(rawURL)
	return strings.Contains(lower, "xhamster") ||
		strings.Contains(lower, "xhwide") ||
		strings.Contains(lower, "xhopen") ||
		strings.Contains(lower, "xhvid")
}

func (e *XHamsterExtractor) fetchPage(ctx context.Context, targetURL string) (string, error) {
	if parsed, err := url.Parse(targetURL); err == nil {
		parsed.Host = "xhamster.com"
		targetURL = parsed.String()
	}

	candidates := []httpx.CandidateRequest{
		{
			URL: targetURL,
			Headers: map[string]string{
				"Cookie": "platform=pc; ageVerified=1; hasVisited=1",
			},
		},
	}

	if parsed, err := url.Parse(targetURL); err == nil {
		m1 := *parsed
		m1.Host = "xhwide.com"
		candidates = append(candidates, httpx.CandidateRequest{
			URL: m1.String(),
			Headers: map[string]string{
				"Cookie": "platform=pc; ageVerified=1; hasVisited=1",
			},
		})

		m2 := *parsed
		m2.Host = "xhopen.com"
		candidates = append(candidates, httpx.CandidateRequest{
			URL: m2.String(),
			Headers: map[string]string{
				"Cookie": "platform=pc; ageVerified=1; hasVisited=1",
			},
		})

		workerURL := CFWorkerProxyBase +
			url.QueryEscape(targetURL) +
			"&referer=" + url.QueryEscape("https://xhamster.com/")
		candidates = append(candidates, httpx.CandidateRequest{
			URL: workerURL,
		})
	}

	raceCtx, cancel := context.WithTimeout(ctx, 5*time.Second)
	defer cancel()

	res, err := httpx.DefaultClient.RaceFetch(raceCtx, candidates, func(status int, body []byte) bool {
		return status == 200 && len(body) > 4000
	})
	if err != nil || res == nil {
		return "", fmt.Errorf("all xhamster mirrors failed: %w", err)
	}

	return string(res.Body), nil
}

func (e *XHamsterExtractor) Extract(ctx context.Context, rawURL string) (*models.ExtractResponse, error) {
	body, err := e.fetchPage(ctx, rawURL)
	if err != nil {
		return &models.ExtractResponse{
			Success:     false,
			OriginalURL: rawURL,
			Message:     "Could not connect to xHamster mirrors.",
		}, err
	}

	// 1. Extract Title
	title := ""
	if match := xhOgTitleRe.FindStringSubmatch(body); len(match) > 1 {
		title = match[1]
	} else if match := xhTitleRe.FindStringSubmatch(body); len(match) > 1 {
		title = match[1]
	}
	title = strings.TrimSpace(xhTitleSuffixRe.ReplaceAllString(title, ""))

	// 2. Extract Thumbnail
	thumb := ""
	if match := xhOgImgRe.FindStringSubmatch(body); len(match) > 1 {
		thumb = match[1]
	}

	// 3. Extract Stream URL & Duration
	streamURL := ""
	duration := ""
	format := "m3u8"
	qualities := make(map[string]string)

	// A. Find master m3u8 in page body
	if match := xhM3u8Re.FindString(body); match != "" {
		streamURL = strings.ReplaceAll(match, `\/`, `/`)
		format = "m3u8"
	}

	// B. Extract metadata from window.initials
	if match := xhInitialsRe.FindStringSubmatch(body); len(match) > 1 {
		var initData map[string]interface{}
		if err := json.Unmarshal([]byte(match[1]), &initData); err == nil {
			if vm, ok := initData["videoModel"].(map[string]interface{}); ok {
				if t, ok := vm["title"].(string); ok && t != "" && title == "" {
					title = t
				}
				if dur, ok := vm["duration"].(float64); ok && dur > 0 {
					duration = strconv.Itoa(int(dur))
				}
				if img, ok := vm["thumbUrl"].(string); ok && img != "" && thumb == "" {
					thumb = img
				}
			}
			if streamURL == "" {
				if xps, ok := initData["xplayerSettings"].(map[string]interface{}); ok {
					if dur, ok := xps["duration"].(float64); ok && dur > 0 && duration == "" {
						duration = strconv.Itoa(int(dur))
					}
				}
			}
		}
	}

	// C. Fallback for direct MP4
	if streamURL == "" {
		if match := xhMp4Re.FindString(body); match != "" {
			streamURL = strings.ReplaceAll(match, `\/`, `/`)
			format = "mp4"
		}
	}

	if streamURL == "" {
		return &models.ExtractResponse{
			Success:     false,
			OriginalURL: rawURL,
			Title:       title,
			Message:     "No playable stream found for xHamster.",
		}, fmt.Errorf("stream not found")
	}

	// Automatically convert AV1 stream to H.264 for mobile / ExoPlayer hardware decoder compatibility
	if strings.Contains(streamURL, ".av1.") {
		streamURL = strings.ReplaceAll(streamURL, ".av1.", ".h264.")
	}

	// Build available qualities if multi-res m3u8
	if strings.Contains(streamURL, "multi=") {
		for _, q := range []string{"1080p", "720p", "480p", "240p", "144p"} {
			if strings.Contains(streamURL, q) {
				var qUrl string
				if strings.Contains(streamURL, "_TPL_.") {
					qUrl = strings.Replace(streamURL, "_TPL_.", q+".", 1)
				} else {
					qUrl = streamURL
				}
				if strings.Contains(qUrl, ".av1.") {
					qUrl = strings.ReplaceAll(qUrl, ".av1.", ".h264.")
				}
				qualities[q] = qUrl
			}
		}
	}

	thumb = strings.ReplaceAll(thumb, `\/`, `/`)
	thumb = strings.ReplaceAll(thumb, `&amp;`, `&`)

	// Ensure _TPL_. placeholder in streamURL is resolved to a playable quality
	if strings.Contains(streamURL, "_TPL_.") {
		if q720, ok := qualities["720p"]; ok && q720 != "" {
			streamURL = q720
		} else if q480, ok := qualities["480p"]; ok && q480 != "" {
			streamURL = q480
		} else if q1080, ok := qualities["1080p"]; ok && q1080 != "" {
			streamURL = q1080
		} else {
			streamURL = strings.Replace(streamURL, "_TPL_.", "720p.", 1)
		}
	}

	return &models.ExtractResponse{
		Success:      true,
		OriginalURL:  rawURL,
		PlayableURL:  streamURL,
		Format:       format,
		Title:        title,
		ThumbnailURL: thumb,
		Duration:     duration,
		Qualities:    qualities,
		Category:     "18+ / Adult",
		Headers: map[string]string{
			"Referer": "https://xhamster.com/",
			"Origin":  "https://xhamster.com",
		},
		NeedsProxy: true,
		Message:    "xHamster stream extracted in hyper-speed 🚀",
	}, nil
}
