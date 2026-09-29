package sites

import (
	"context"
	"fmt"
	"html"
	"io"
	"net/http"
	"net/url"
	"regexp"
	"strconv"
	"strings"
	"time"
	"url-video-stream-server/internal/models"
)

var (
	// Precompiled VK regex patterns
	vkReVideo           = regexp.MustCompile(`(?:video|clip|z=video|z=clip)(-?\d+)_(\d+)`)
	vkReHLS             = regexp.MustCompile(`"(?:hls|hls_live)"\s*:\s*"([^"]+)"`)
	vkReM3U8            = regexp.MustCompile(`https?://[^"'\s<>]+\.m3u8[^"'\s<>]*`)
	vkReQual            = regexp.MustCompile(`"url(240|360|480|720|1080|1440|2160)"\s*:\s*"([^"]+)"`)
	vkReTitle           = regexp.MustCompile(`"(?:md_title|title)"\s*:\s*"([^"]+)"`)
	vkReHTMLTitle       = regexp.MustCompile(`(?i)<title>(.*?)(?:\| VK.*)?</title>`)
	vkReDur             = regexp.MustCompile(`"duration"\s*:\s*(\d+)`)
	vkReVideoThumb1280  = regexp.MustCompile(`https?://sun9-\d+\.userapi\.com/impg/[^"'\s<>]+size=1280x720[^"'\s<>]*type=video_thumb`)
	vkReVideoThumbAny   = regexp.MustCompile(`https?://sun9-\d+\.userapi\.com/impg/[^"'\s<>]+type=video_thumb`)
	vkReOkPreview       = regexp.MustCompile(`https?://[^"'\s<>]*getVideoPreview[^"'\s<>]*fn=vid_w`)
	vkReOkAny           = regexp.MustCompile(`https?://[^"'\s<>]*getVideoPreview[^"'\s<>]*`)
	vkReOg              = regexp.MustCompile(`(?:property="og:image"|name="twitter:image")\s+content="(https?:[^"]+)"`)
	vkThumbKeyRes       = []*regexp.Regexp{
		regexp.MustCompile(`"jpg_1080"\s*:\s*"(https?:[^"]+)"`),
		regexp.MustCompile(`"jpg_720"\s*:\s*"(https?:[^"]+)"`),
		regexp.MustCompile(`"jpg_480"\s*:\s*"(https?:[^"]+)"`),
		regexp.MustCompile(`"jpg_360"\s*:\s*"(https?:[^"]+)"`),
		regexp.MustCompile(`"jpg"\s*:\s*"(https?:[^"]+)"`),
		regexp.MustCompile(`"thumb_1080"\s*:\s*"(https?:[^"]+)"`),
		regexp.MustCompile(`"thumb_720"\s*:\s*"(https?:[^"]+)"`),
		regexp.MustCompile(`"thumb"\s*:\s*"(https?:[^"]+)"`),
	}
)

type VKExtractor struct{}

func NewVKExtractor() *VKExtractor {
	return &VKExtractor{}
}

func (e *VKExtractor) Name() string {
	return "vk"
}

func (e *VKExtractor) Domains() []string {
	return []string{
		"vk.com",
		"m.vk.com",
		"vkvideo.ru",
		"m.vkvideo.ru",
		"vk.ru",
		"m.vk.ru",
		"daxab.com",
	}
}

func (e *VKExtractor) IsMatch(rawURL string) bool {
	lower := strings.ToLower(rawURL)
	for _, d := range e.Domains() {
		if strings.Contains(lower, d) {
			return true
		}
	}
	return false
}

func (e *VKExtractor) Extract(ctx context.Context, rawURL string) (*models.ExtractResponse, error) {
	// Parse oid and id
	var oid, id string

	if strings.Contains(rawURL, "oid=") && strings.Contains(rawURL, "id=") {
		u, err := url.Parse(rawURL)
		if err == nil {
			q := u.Query()
			oid = q.Get("oid")
			id = q.Get("id")
		}
	}

	if oid == "" || id == "" {
		match := vkReVideo.FindStringSubmatch(rawURL)
		if len(match) > 2 {
			oid = match[1]
			id = match[2]
		}
	}

	if oid == "" || id == "" {
		return nil, fmt.Errorf("could not parse VK video ID from %s", rawURL)
	}

	client := &http.Client{
		Timeout: 8 * time.Second,
	}

	// ─── Step 1: Query video_ext.php embed directly ───────────────────────────
	embedURL := fmt.Sprintf("https://vk.com/video_ext.php?oid=%s&id=%s", oid, id)
	req, err := http.NewRequestWithContext(ctx, "GET", embedURL, nil)
	if err == nil {
		req.Header.Set("User-Agent", "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/122.0.0.0 Safari/537.36")
		req.Header.Set("Accept-Language", "en-US,en;q=0.9")
		req.Header.Set("Referer", "https://vk.com/")

		resp, err := client.Do(req)
		if err == nil {
			body, _ := io.ReadAll(resp.Body)
			resp.Body.Close()
			bodyStr := string(body)

			if res := parseVKResponse(rawURL, bodyStr); res != nil {
				return res, nil
			}
		}
	}

	// ─── Step 2: Fallback to al_video.php POST API ─────────────────────────────
	data := url.Values{}
	data.Set("act", "show")
	data.Set("al", "1")
	data.Set("video", fmt.Sprintf("%s_%s", oid, id))
	data.Set("autoplay", "1")

	reqPost, err := http.NewRequestWithContext(ctx, "POST", "https://vk.com/al_video.php", strings.NewReader(data.Encode()))
	if err == nil {
		reqPost.Header.Set("User-Agent", "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/122.0.0.0 Safari/537.36")
		reqPost.Header.Set("Content-Type", "application/x-www-form-urlencoded")
		reqPost.Header.Set("X-Requested-With", "XMLHttpRequest")
		reqPost.Header.Set("Referer", "https://vk.com/")

		respPost, err := client.Do(reqPost)
		if err == nil {
			body, _ := io.ReadAll(respPost.Body)
			respPost.Body.Close()
			bodyStr := string(body)

			if res := parseVKResponse(rawURL, bodyStr); res != nil {
				return res, nil
			}
		}
	}

	return nil, fmt.Errorf("no playable stream found for VK video %s_%s", oid, id)
}

func parseVKResponse(originalURL string, bodyStr string) *models.ExtractResponse {
	cleanStr := strings.ReplaceAll(bodyStr, `\/`, `/`)

	var hlsURL string
	if m := vkReHLS.FindStringSubmatch(cleanStr); len(m) > 1 {
		hlsURL = html.UnescapeString(m[1])
	}
	if hlsURL == "" {
		if m := vkReM3U8.FindString(cleanStr); m != "" {
			hlsURL = html.UnescapeString(m)
		}
	}

	qualities := make(map[string]string)
	for _, match := range vkReQual.FindAllStringSubmatch(cleanStr, -1) {
		qualities[match[1]+"p"] = html.UnescapeString(match[2])
	}

	if hlsURL == "" && len(qualities) == 0 {
		return nil
	}

	// Title
	title := "VK Video"
	if m := vkReTitle.FindStringSubmatch(cleanStr); len(m) > 1 {
		title = html.UnescapeString(m[1])
	}
	if title == "VK Video" {
		if m := vkReHTMLTitle.FindStringSubmatch(bodyStr); len(m) > 1 {
			t := strings.TrimSpace(html.UnescapeString(m[1]))
			if t != "" && !strings.Contains(t, "VK |") && !strings.Contains(t, "VK Video") {
				title = t
			}
		}
	}

	// High-Resolution Video Thumbnail (filter out avatars, icons, favicons)
	thumb := parseVKThumbnail(cleanStr)

	// Duration
	var duration int
	if m := vkReDur.FindStringSubmatch(cleanStr); len(m) > 1 {
		duration, _ = strconv.Atoi(m[1])
	}

	durationStr := ""
	if duration > 0 {
		h := duration / 3600
		m := (duration % 3600) / 60
		s := duration % 60
		if h > 0 {
			durationStr = fmt.Sprintf("%02d:%02d:%02d", h, m, s)
		} else {
			durationStr = fmt.Sprintf("%02d:%02d", m, s)
		}
	}

	streamURL := hlsURL
	format := "m3u8"
	if streamURL == "" {
		for _, q := range []string{"1080p", "720p", "480p", "360p", "240p"} {
			if u, ok := qualities[q]; ok && u != "" {
				streamURL = u
				format = "mp4"
				break
			}
		}
	}

	headers := map[string]string{
		"User-Agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/122.0.0.0 Safari/537.36",
		"Referer":    "https://vk.com/",
	}

	return &models.ExtractResponse{
		Success:      true,
		OriginalURL:  originalURL,
		PlayableURL:  streamURL,
		Format:       format,
		Title:        title,
		ThumbnailURL: thumb,
		Duration:     durationStr,
		Qualities:    qualities,
		Headers:      headers,
		Message:      "VK stream extracted in hyper-speed 🚀",
	}
}

func parseVKThumbnail(cleanStr string) string {
	// 1. High-Resolution direct JSON keys
	for _, reKey := range vkThumbKeyRes {
		if m := reKey.FindStringSubmatch(cleanStr); len(m) > 1 {
			u := html.UnescapeString(m[1])
			if isValidVideoThumbnail(u) {
				return u
			}
		}
	}

	// 2. High-Resolution userapi video_thumb URLs
	if m := vkReVideoThumb1280.FindString(cleanStr); m != "" {
		return html.UnescapeString(m)
	}

	if m := vkReVideoThumbAny.FindString(cleanStr); m != "" {
		return html.UnescapeString(m)
	}

	// 3. OKCDN getVideoPreview for this video
	if m := vkReOkPreview.FindString(cleanStr); m != "" {
		return html.UnescapeString(m)
	}

	if m := vkReOkAny.FindString(cleanStr); m != "" {
		return html.UnescapeString(m)
	}

	// 4. Meta og:image or twitter:image
	if m := vkReOg.FindStringSubmatch(cleanStr); len(m) > 1 {
		u := html.UnescapeString(m[1])
		if isValidVideoThumbnail(u) {
			return u
		}
	}

	return ""
}

func isValidVideoThumbnail(u string) bool {
	lower := strings.ToLower(u)
	if strings.Contains(lower, "vkuserphoto") ||
		strings.Contains(lower, "fav_vk") ||
		strings.Contains(lower, "favicon") ||
		strings.Contains(lower, "logo") ||
		strings.Contains(lower, "icon") ||
		strings.Contains(lower, "blank.gif") {
		return false
	}
	return strings.Contains(lower, ".jpg") ||
		strings.Contains(lower, ".jpeg") ||
		strings.Contains(lower, ".webp") ||
		strings.Contains(lower, ".png") ||
		strings.Contains(lower, "getvideopreview") ||
		strings.Contains(lower, "video_thumb")
}
