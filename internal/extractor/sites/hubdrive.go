package sites

import (
	"context"
	"encoding/base64"
	"fmt"
	"html"
	"net/url"
	"regexp"
	"strings"
	"url-video-stream-server/internal/httpx"
	"url-video-stream-server/internal/models"
)

var (
	hubCloudLinkRe   = regexp.MustCompile(`href=["'](https?://hubcloud\.[a-zA-Z0-9.-]+/drive/[a-zA-Z0-9_-]+)["']`)
	gamerxytLinkRe   = regexp.MustCompile(`href=["'](https?://(?:gamerxyt\.com|[^"'/]+)/hubcloud\.php\?[^"']+)["']`)
	gamerxytAnyRe    = regexp.MustCompile(`https?://gamerxyt\.com/hubcloud\.php\?[^\s"'<>]+`)
	gamerxytVarRe    = regexp.MustCompile(`var\s+url\s*=\s*['"](https?://[^'"]+)['"]`)
	hbplayParamRe    = regexp.MustCompile(`hbplay\.pages\.dev/\?u=([A-Za-z0-9+/=]+)`)
	r2AnyLinkRe      = regexp.MustCompile(`https?://[^\s"'<>]+\.r2\.cloudflarestorage\.com/[^\s"'<>]+`)
	cdnDirectLinkRe  = regexp.MustCompile(`href=["'](https?://cdn\.[^"']+\.(?:mkv|mp4|webm|mov|avi)[^"']*)["']`)
	cdnGeneralLinkRe = regexp.MustCompile(`href=["'](https?://cdn\.[^"']+)["']`)
	gpdlDirectLinkRe = regexp.MustCompile(`https?://gpdl\.[^\s"'<>]+`)
	pixeldrainLinkRe = regexp.MustCompile(`https?://pixeldrain\.[^/]+/u/([a-zA-Z0-9]+)`)
	directMediaHrefRe= regexp.MustCompile(`href=["'](https?://[^"']+\.(?:mkv|mp4|webm|avi|mov)[^"']*)["']`)
	downloadBtnHrefRe= regexp.MustCompile(`(?i)<a[^>]+href=["'](https?://[^"']+)["'][^>]*>(?:[^<]*Download[^<]*)</a>`)
	hubPageTitleRe   = regexp.MustCompile(`(?i)<title[^>]*>([^<]+)</title>`)
	hubCardHeaderRe  = regexp.MustCompile(`(?i)<div[^>]*class=["'][^"']*card-header[^"']*["'][^>]*>([^<]+)</div>`)

	// Google User Content video source - HubCloud/Gamerxyt sometimes embeds the
	// media directly in a hidden <video><source> tag as a GoogleUserContent URL.
	// e.g. <source src="https://lh3.googleusercontent.com/pw/AP1G...=m18" type="video/mp4">
	googleUCVideoRe = regexp.MustCompile(`(?i)<source[^>]+src=["'](https://lh3\.googleusercontent\.com/[^"'#\s]+)["']`)
	googleUCAnyRe   = regexp.MustCompile(`https://lh3\.googleusercontent\.com/[^\s"'<>#]+`)
)

type HubDriveExtractor struct{}

func NewHubDriveExtractor() *HubDriveExtractor {
	return &HubDriveExtractor{}
}

func (e *HubDriveExtractor) Name() string {
	return "hubdrive"
}

func (e *HubDriveExtractor) Domains() []string {
	return []string{
		"hubdrive.pics", "hubdrive.in", "hubdrive.me", "hubdrive.club", "hubdrive",
		"hubcloud.ist", "hubcloud.fans", "hubcloud.club", "hubcloud.lol", "hubcloud.cx",
		"hubcloud.co", "hubcloud.in", "hubcloud",
		"gamerxyt.com", "drivehub.ws", "drivehub", "gdflix.dev", "gdflix.pro", "gdflix",
	}
}

func (e *HubDriveExtractor) IsMatch(rawURL string) bool {
	lower := strings.ToLower(rawURL)
	return strings.Contains(lower, "hubdrive") ||
		strings.Contains(lower, "hubcloud") ||
		strings.Contains(lower, "gamerxyt.com") ||
		strings.Contains(lower, "drivehub") ||
		strings.Contains(lower, "gdflix")
}

func (e *HubDriveExtractor) Extract(ctx context.Context, rawURL string) (*models.ExtractResponse, error) {
	cleanURL := strings.TrimSpace(rawURL)
	if cleanURL == "" {
		return nil, fmt.Errorf("empty hubdrive URL provided")
	}

	stdHeaders := map[string]string{
		"User-Agent":      "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36",
		"Accept":          "text/html,application/xhtml+xml,application/xml;q=0.9,image/avif,image/webp,*/*;q=0.8",
		"Accept-Language": "en-US,en;q=0.9",
		"Referer":         cleanURL,
	}

	var pageTitle string
	currentURL := cleanURL

	// â”€â”€ STEP 1: Handle HubDrive page (e.g. https://hubdrive.pics/file/3104762054) â”€â”€
	if strings.Contains(strings.ToLower(currentURL), "hubdrive") {
		bodyBytes, code, err := httpx.DefaultClient.FastGet(ctx, currentURL, stdHeaders, 512*1024)
		if err != nil || code != 200 {
			return nil, fmt.Errorf("hubdrive request failed (code %d): %v", code, err)
		}
		bodyStr := string(bodyBytes)

		// Extract Title
		if matches := hubCardHeaderRe.FindStringSubmatch(bodyStr); len(matches) > 1 {
			pageTitle = cleanTitle(matches[1])
		} else if matches := hubPageTitleRe.FindStringSubmatch(bodyStr); len(matches) > 1 {
			pageTitle = cleanTitle(matches[1])
		}

		// Find HubCloud Link
		if matches := hubCloudLinkRe.FindStringSubmatch(bodyStr); len(matches) > 1 {
			currentURL = strings.TrimSpace(matches[1])
		} else {
			// Check any other cloud links in page
			matchesAll := regexp.MustCompile(`href=["'](https?://[^"']*(?:hubcloud|drivehub|gdflix)[^"']+)["']`).FindAllStringSubmatch(bodyStr, -1)
			for _, m := range matchesAll {
				if len(m) > 1 && !strings.Contains(m[1], "hubdrive.pics/file") {
					currentURL = strings.TrimSpace(m[1])
					break
				}
			}
		}
	}

	// â”€â”€ STEP 2: Handle HubCloud page (e.g. https://hubcloud.ist/drive/e1pfp7lpfmo9ptn) â”€â”€
	if strings.Contains(strings.ToLower(currentURL), "hubcloud") || strings.Contains(strings.ToLower(currentURL), "drivehub") {
		bodyBytes, code, err := httpx.DefaultClient.FastGet(ctx, currentURL, stdHeaders, 512*1024)
		if err != nil || code != 200 {
			return nil, fmt.Errorf("hubcloud request failed (code %d): %v", code, err)
		}
		bodyStr := strings.ReplaceAll(string(bodyBytes), "&amp;", "&")

		if pageTitle == "" {
			if matches := hubCardHeaderRe.FindStringSubmatch(bodyStr); len(matches) > 1 {
				pageTitle = cleanTitle(matches[1])
			} else if matches := hubPageTitleRe.FindStringSubmatch(bodyStr); len(matches) > 1 {
				pageTitle = cleanTitle(matches[1])
			}
		}

		// Check for Gamerxyt / Hubcloud.php download resolver URL
		if matches := gamerxytAnyRe.FindStringSubmatch(bodyStr); len(matches) > 0 {
			currentURL = html.UnescapeString(strings.TrimSpace(matches[0]))
		} else if matches := gamerxytLinkRe.FindStringSubmatch(bodyStr); len(matches) > 1 {
			currentURL = html.UnescapeString(strings.TrimSpace(matches[1]))
		} else if matches := gamerxytVarRe.FindStringSubmatch(bodyStr); len(matches) > 1 {
			currentURL = html.UnescapeString(strings.TrimSpace(matches[1]))
		}
	}

	// â”€â”€ STEP 3: Handle Gamerxyt / Resolver page & Extract Direct Playable Media Stream â”€â”€
	var directPlayableURL string

	if strings.Contains(strings.ToLower(currentURL), "gamerxyt.com") || strings.Contains(strings.ToLower(currentURL), "hubcloud.php") {
		gamerHeaders := map[string]string{
			"User-Agent":      "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36",
			"Accept":          "text/html,application/xhtml+xml,application/xml;q=0.9,image/avif,image/webp,*/*;q=0.8",
			"Accept-Language": "en-US,en;q=0.9",
			"Referer":         "https://hubcloud.ist/",
		}

		bodyBytes, code, err := httpx.DefaultClient.FastGet(ctx, currentURL, gamerHeaders, 512*1024)
		if err != nil || code != 200 {
			return nil, fmt.Errorf("gamerxyt resolver request failed (code %d): %v", code, err)
		}
		bodyStr := string(bodyBytes)

		if pageTitle == "" {
			if matches := hubPageTitleRe.FindStringSubmatch(bodyStr); len(matches) > 1 {
				pageTitle = cleanTitle(matches[1])
			}
		}

		// Priority 1: Google User Content <video><source> embed — HubCloud/Gamerxyt
		// injects the actual media into a hidden <video> tag using a lh3.googleusercontent.com
		// URL. This is the most reliable signal when present.
		if matches := googleUCVideoRe.FindStringSubmatch(bodyStr); len(matches) > 1 {
			directPlayableURL = strings.TrimSpace(matches[1])
		}
		if directPlayableURL == "" {
			if matches := googleUCAnyRe.FindStringSubmatch(bodyStr); len(matches) > 0 {
				directPlayableURL = strings.TrimSpace(matches[0])
			}
		}

		// Priority 2: hbplay.pages.dev/?u=<base64> decode
		if directPlayableURL == "" {
			if matches := hbplayParamRe.FindStringSubmatch(bodyStr); len(matches) > 1 {
			if decodedBytes, err := base64.StdEncoding.DecodeString(matches[1]); err == nil {
				decoded := string(decodedBytes)
				if strings.HasPrefix(decoded, "http") {
					directPlayableURL = decoded
				}
			}
		}
		}

		// Priority 3: Cloudflare R2 Direct Stream anywhere in script / HTML
		if directPlayableURL == "" {
			if matches := r2AnyLinkRe.FindStringSubmatch(bodyStr); len(matches) > 0 {
				directPlayableURL = html.UnescapeString(strings.TrimSpace(matches[0]))
			}
		}

		// Priority 4: High-Speed CDN Direct Stream (e.g. cdn.lenin.buzz)
		if directPlayableURL == "" {
			if matches := cdnDirectLinkRe.FindStringSubmatch(bodyStr); len(matches) > 1 {
				directPlayableURL = html.UnescapeString(strings.TrimSpace(matches[1]))
			} else if matches := cdnGeneralLinkRe.FindStringSubmatch(bodyStr); len(matches) > 1 {
				directPlayableURL = html.UnescapeString(strings.TrimSpace(matches[1]))
			}
		}

		// Priority 5: 10Gbps High Speed Server Stream (GPDL)
		if directPlayableURL == "" {
			if matches := gpdlDirectLinkRe.FindStringSubmatch(bodyStr); len(matches) > 0 {
				directPlayableURL = html.UnescapeString(strings.TrimSpace(matches[0]))
			}
		}

		// Priority 6: PixelDrain API direct stream
		if directPlayableURL == "" {
			if matches := pixeldrainLinkRe.FindStringSubmatch(bodyStr); len(matches) > 1 {
				directPlayableURL = fmt.Sprintf("https://pixeldrain.com/api/file/%s", matches[1])
			}
		}

		// Priority 7: Any Direct Media link (.mkv, .mp4)
		if directPlayableURL == "" {
			if matches := directMediaHrefRe.FindStringSubmatch(bodyStr); len(matches) > 1 {
				directPlayableURL = html.UnescapeString(strings.TrimSpace(matches[1]))
			}
		}

		// Priority 8: Any Download anchor button href
		if directPlayableURL == "" {
			matchesAll := downloadBtnHrefRe.FindAllStringSubmatch(bodyStr, -1)
			for _, m := range matchesAll {
				if len(m) > 1 {
					href := html.UnescapeString(strings.TrimSpace(m[1]))
					if strings.HasPrefix(href, "http") && !strings.Contains(href, "login") && !strings.Contains(href, "tinyurl") {
						directPlayableURL = href
						break
					}
				}
			}
		}
	}

	if directPlayableURL == "" {
		return nil, fmt.Errorf("could not extract direct stream URL from HubDrive link: %s", rawURL)
	}

	if pageTitle == "" {
		if parsed, err := url.Parse(directPlayableURL); err == nil {
			pageTitle = parsed.Path
			if idx := strings.LastIndex(pageTitle, "/"); idx != -1 {
				pageTitle = pageTitle[idx+1:]
			}
		}
		if pageTitle == "" {
			pageTitle = "HubDrive Stream"
		}
	}

	// Detect format
	format := "mkv"
	lowerPlay := strings.ToLower(directPlayableURL)
	if strings.Contains(lowerPlay, ".mp4") {
		format = "mp4"
	} else if strings.Contains(lowerPlay, ".m3u8") {
		format = "m3u8"
	} else if strings.Contains(lowerPlay, ".webm") {
		format = "webm"
	}

	// Detect Quality
	quality := "1080p FHD"
	if strings.Contains(pageTitle, "2160p") || strings.Contains(pageTitle, "4K") {
		quality = "4K 2160p UHD"
	} else if strings.Contains(pageTitle, "1080p") {
		quality = "1080p FHD"
	} else if strings.Contains(pageTitle, "720p") {
		quality = "720p HD"
	} else if strings.Contains(pageTitle, "480p") {
		quality = "480p SD"
	}

	headers := map[string]string{
		"User-Agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36",
	}
	if !strings.Contains(directPlayableURL, "r2.cloudflarestorage.com") && !strings.Contains(directPlayableURL, "X-Amz-Signature") {
		headers["Referer"] = "https://gamerxyt.com/"
	}

	return &models.ExtractResponse{
		Success:     true,
		OriginalURL: cleanURL,
		PlayableURL: directPlayableURL,
		Title:       pageTitle,
		Format:      format,
		Category:    "Movies",
		Qualities: map[string]string{
			quality: directPlayableURL,
		},
		Headers: headers,
		Message: "HubDrive fast stream extracted successfully ðŸš€",
	}, nil
}

func cleanTitle(raw string) string {
	t := strings.TrimSpace(raw)
	t = strings.TrimPrefix(t, "HubDrive | ")
	t = strings.TrimPrefix(t, "HubCloud | ")
	t = strings.TrimPrefix(t, "HubDrive - ")
	t = strings.TrimPrefix(t, "HubCloud - ")
	return strings.TrimSpace(t)
}
