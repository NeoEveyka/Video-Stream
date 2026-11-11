package sites

import (
	"context"
	"fmt"
	"html"
	"net/url"
	"path"
	"regexp"
	"strings"
	"url-video-stream-server/internal/httpx"
	"url-video-stream-server/internal/models"
)

var (
	// Precompiled HotPic / Kiwi Regex patterns
	hpVideoTagRe       = regexp.MustCompile(`(?i)<video\b[^>]*>`)
	hpSrcAttrRe        = regexp.MustCompile(`(?i)\bsrc=["']([^"'\s]+)["']`)
	hpPosterAttrRe     = regexp.MustCompile(`(?i)\bposter=["']([^"'\s]+)["']`)
	hpDataJidRe        = regexp.MustCompile(`(?i)\bdata-jid=["']([^"'\s]+)["']`)
	hpDataVtRe         = regexp.MustCompile(`(?i)\bdata-vt=["']([^"']+)["']`)
	hpPostThumbnailRe  = regexp.MustCompile(`(?i)<img[^>]*class=["'][^"']*post_thumbnail[^"']*["'][^>]*src=["']([^"'\s]+)["']`)
	hpOverlayContentRe = regexp.MustCompile(`(?i)class=["'][^"']*overlay_content[^"']*["'][^>]*>[\s\S]*?<a[^>]*>([\s\S]*?)<\/a>`)
	hpTitleTagRe       = regexp.MustCompile(`(?i)<title[^>]*>(.*?)</title>`)
	hpUploaderRe       = regexp.MustCompile(`(?i)\/videos\/([^\/]+)\/`)
	hpDirectMediaRe    = regexp.MustCompile(`(?i)https?:\/\/[^\s"'<>]+\.(?:mp4|m3u8|webm)(?:\?[^\s"'<>]*)?`)
)

type HotPicExtractor struct{}

func NewHotPicExtractor() *HotPicExtractor {
	return &HotPicExtractor{}
}

func (e *HotPicExtractor) Name() string {
	return "hotpic"
}

func (e *HotPicExtractor) Domains() []string {
	return []string{
		"hotpic2.cc",
		"hotpic.cc",
		"hotpic.me",
		"hotpic1.cc",
		"kiwi99.space",
		"kiwi100.space",
		"cdn3.kiwi99.space",
		"videos.kiwi99.space",
	}
}

func (e *HotPicExtractor) IsMatch(rawURL string) bool {
	lower := strings.ToLower(rawURL)
	if strings.Contains(lower, "hotpic") || strings.Contains(lower, "kiwi") {
		return true
	}
	if (strings.Contains(lower, "/videos/") || strings.Contains(lower, "/uploads/")) &&
		(strings.Contains(lower, ".space") || strings.Contains(lower, ".cc") || strings.Contains(lower, ".me")) {
		return true
	}
	return false
}

func (e *HotPicExtractor) Extract(ctx context.Context, rawURL string) (*models.ExtractResponse, error) {
	cleanURL := strings.TrimSpace(rawURL)
	if cleanURL == "" {
		return nil, fmt.Errorf("empty HotPic URL provided")
	}

	headers := map[string]string{
		"User-Agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36",
		"Referer":    "https://hotpic2.cc/",
		"Origin":     "https://hotpic2.cc",
		"Accept":     "text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8",
	}

	// ─── Fast-Path 0: Direct Media Link (<0.01ms latency) ───────────────────────
	parsed, parseErr := url.Parse(cleanURL)
	if parseErr == nil {
		cleanPath := strings.ToLower(parsed.Path)
		if strings.HasSuffix(cleanPath, ".mp4") || strings.HasSuffix(cleanPath, ".m3u8") || strings.HasSuffix(cleanPath, ".webm") {
			fileName := path.Base(parsed.Path)
			title := strings.TrimSuffix(fileName, path.Ext(fileName))

			uploader := ""
			if m := hpUploaderRe.FindStringSubmatch(cleanURL); len(m) > 1 {
				uploader = m[1]
				title = fmt.Sprintf("%s - %s", uploader, title)
			}

			thumb := ""
			if uploader != "" && title != "" {
				baseId := strings.TrimSuffix(path.Base(parsed.Path), path.Ext(parsed.Path))
				thumb = fmt.Sprintf("https://videos.kiwi99.space/videos/%s/thumb/%s.webp", uploader, baseId)
			} else if strings.Contains(cleanURL, "/uploads/") {
				dir := path.Dir(parsed.Path)
				base := strings.TrimSuffix(path.Base(parsed.Path), path.Ext(parsed.Path))
				scheme := parsed.Scheme
				if scheme == "" {
					scheme = "https"
				}
				host := parsed.Host
				if host == "" {
					host = "cdn3.kiwi99.space"
				}
				thumb = fmt.Sprintf("%s://%s%s/thumb/%s.webp", scheme, host, dir, base)
			}

			return &models.ExtractResponse{
				Success:      true,
				OriginalURL:  cleanURL,
				PlayableURL:  cleanURL,
				Format:       "mp4",
				Title:        title,
				ThumbnailURL: thumb,
				Category:     "18+ / Adult",
				Headers:      headers,
				Message:      "Direct HotPic media stream resolved in 0.01ms ⚡",
			}, nil
		}
	}

	// ─── Fast-Path 1: Web Page HTML Extraction (Video or Album page) ─────────────
	bodyBytes, code, err := httpx.DefaultClient.FastGet(ctx, cleanURL, headers, 512*1024)
	if err != nil || code != 200 {
		return nil, fmt.Errorf("failed to fetch HotPic page: %v (status code: %d)", err, code)
	}
	body := string(bodyBytes)

	streamURL := ""
	thumbURL := ""
	title := ""
	uploader := ""
	jid := ""

	// 1. Scan for <video> tags
	videoMatches := hpVideoTagRe.FindAllString(body, -1)
	for _, vTag := range videoMatches {
		if srcM := hpSrcAttrRe.FindStringSubmatch(vTag); len(srcM) > 1 {
			candidate := strings.TrimSpace(srcM[1])
			if candidate != "" && !strings.Contains(candidate, "default.svg") {
				streamURL = candidate
			}
		}
		if vtM := hpDataVtRe.FindStringSubmatch(vTag); len(vtM) > 1 {
			title = html.UnescapeString(strings.TrimSpace(vtM[1]))
		}
		if jidM := hpDataJidRe.FindStringSubmatch(vTag); len(jidM) > 1 {
			jid = strings.TrimSpace(jidM[1])
		}
		if posterM := hpPosterAttrRe.FindStringSubmatch(vTag); len(posterM) > 1 {
			thumbURL = strings.TrimSpace(posterM[1])
		}
		if streamURL != "" {
			break
		}
	}

	// 2. Fallback: post_thumbnail extraction
	if thumbURL == "" {
		if thumbM := hpPostThumbnailRe.FindStringSubmatch(body); len(thumbM) > 1 {
			thumbURL = strings.TrimSpace(thumbM[1])
		}
	}

	// 3. Fallback: overlay_content title
	if title == "" {
		if ovM := hpOverlayContentRe.FindStringSubmatch(body); len(ovM) > 1 {
			cleanOv := regexp.MustCompile(`<[^>]*>`).ReplaceAllString(ovM[1], "")
			title = html.UnescapeString(strings.TrimSpace(cleanOv))
		}
	}

	// 4. Fallback: <title> tag
	if title == "" {
		if tM := hpTitleTagRe.FindStringSubmatch(body); len(tM) > 1 {
			rawTitle := html.UnescapeString(strings.TrimSpace(tM[1]))
			title = strings.TrimSpace(regexp.MustCompile(`(?i)\s*[-|–]\s*HotPic.*$`).ReplaceAllString(rawTitle, ""))
		}
	}

	// 5. Fallback: Scan any direct media URL in the HTML
	if streamURL == "" {
		if mediaM := hpDirectMediaRe.FindString(body); mediaM != "" {
			streamURL = mediaM
		}
	}

	if streamURL == "" {
		return nil, fmt.Errorf("no playable HotPic video stream found on page")
	}

	// Normalize relative stream URLs
	if strings.HasPrefix(streamURL, "//") {
		streamURL = "https:" + streamURL
	} else if strings.HasPrefix(streamURL, "/videos/") {
		streamURL = "https://videos.kiwi99.space" + streamURL
	} else if strings.HasPrefix(streamURL, "/uploads/") {
		streamURL = "https://cdn3.kiwi99.space" + streamURL
	}

	// Extract uploader from stream URL if available
	if uM := hpUploaderRe.FindStringSubmatch(streamURL); len(uM) > 1 {
		uploader = uM[1]
	}

	if jid == "" && streamURL != "" {
		jid = strings.TrimSuffix(path.Base(streamURL), path.Ext(streamURL))
	}

	if title == "" {
		if uploader != "" {
			title = fmt.Sprintf("%s - %s", uploader, jid)
		} else {
			title = fmt.Sprintf("HotPic Video %s", jid)
		}
	}

	// Normalize thumbnail URL
	if thumbURL != "" {
		if strings.HasPrefix(thumbURL, "//") {
			thumbURL = "https:" + thumbURL
		} else if strings.HasPrefix(thumbURL, "/videos/") {
			thumbURL = "https://videos.kiwi99.space" + thumbURL
		} else if strings.HasPrefix(thumbURL, "/uploads/") {
			thumbURL = "https://cdn3.kiwi99.space" + thumbURL
		}
	} else if uploader != "" && jid != "" {
		thumbURL = fmt.Sprintf("https://videos.kiwi99.space/videos/%s/thumb/%s.webp", uploader, jid)
	} else if strings.Contains(streamURL, "/uploads/") {
		if u, err := url.Parse(streamURL); err == nil {
			dir := path.Dir(u.Path)
			base := strings.TrimSuffix(path.Base(u.Path), path.Ext(u.Path))
			thumbURL = fmt.Sprintf("https://cdn3.kiwi99.space%s/thumb/%s.webp", dir, base)
		}
	}

	return &models.ExtractResponse{
		Success:      true,
		OriginalURL:  cleanURL,
		PlayableURL:  streamURL,
		Format:       "mp4",
		Title:        title,
		ThumbnailURL: thumbURL,
		Category:     "18+ / Adult",
		Headers:      headers,
		Message:      "HotPic stream extracted at light speed ⚡",
	}, nil
}
