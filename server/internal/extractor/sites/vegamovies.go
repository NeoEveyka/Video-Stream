package sites

import (
	"context"
	"crypto/rand"
	"encoding/hex"
	"encoding/json"
	"fmt"
	"io"
	"net/http"
	"net/url"
	"regexp"
	"strings"
	"time"
	"url-video-stream-server/internal/httpx"
	"url-video-stream-server/internal/models"
)

var (
	indStreamConfigRe = regexp.MustCompile(`(?s)(?:const|let|var)\s+IndStreamPlayerConfigs\s*=\s*\{([^}]+)\}`)
	indStreamSrcRe    = regexp.MustCompile(`src\s*:\s*['"]([^'"]+)['"]`)
	slastPlayIframeRe = regexp.MustCompile(`https?://(?:slast\d*did\.com|[^"'/]+\.com)/play/([a-zA-Z0-9_-]+)`)
	hdvbPlayerRe      = regexp.MustCompile(`(?s)new\s+HDVBPlayer\(\s*(\{.+?\})\s*\)`)
	hdvbP3Re          = regexp.MustCompile(`(?s)let\s+p3\s*=\s*(\{.+?\});\s*(?:var|let|const)?\s*ppl\s*=\s*new\s+HDVBPlayer`)
	m3u8QualityRe     = regexp.MustCompile(`(?:RESOLUTION=(\d+x\d+)|BANDWIDTH=\d+).*?\n([^\r\n#]+\.m3u8)`)
)

type VegaMoviesExtractor struct {
	client *httpx.Client
}

func NewVegaMoviesExtractor() *VegaMoviesExtractor {
	return &VegaMoviesExtractor{
		client: httpx.DefaultClient,
	}
}

func (e *VegaMoviesExtractor) Name() string {
	return "vegamovies"
}

func (e *VegaMoviesExtractor) Domains() []string {
	return []string{
		"vegamoviess.actor", "vegamoviess.nl", "vegamoviess.io", "vegamoviess.build",
		"vegamovies.yt", "vegamovies.im", "vegamovies.ph", "vegamovies.dad",
		"vegamovies.ws", "vegamovies.is", "vegamovies.ps", "vegamovies.pe",
		"vegamovies", "fast-dl.one", "nexdrive.you", "nexdrive.bet",
		"slast430did.com", "allmovieland.link", "qixno442run.com",
	}
}

func (e *VegaMoviesExtractor) IsMatch(rawURL string) bool {
	lower := strings.ToLower(rawURL)
	return strings.Contains(lower, "vegamovies") ||
		strings.Contains(lower, "fast-dl") ||
		strings.Contains(lower, "nexdrive") ||
		strings.Contains(lower, "slast") ||
		strings.Contains(lower, "allmovieland.link") ||
		strings.Contains(lower, "qixno442run.com")
}

func (e *VegaMoviesExtractor) resolveFastDlStream(ctx context.Context, fastDlURL string) (string, error) {
	headers := map[string]string{
		"User-Agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36",
		"Referer":    "https://nexdrive.you/",
		"Accept":     "text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8",
	}

	body, code, err := e.client.FastGet(ctx, fastDlURL, headers, 1024*1024)
	if err != nil || code != 200 {
		return "", fmt.Errorf("failed to fetch fast-dl page (code %d): %v", code, err)
	}

	dlMatch := regexp.MustCompile(`(?i)href=["'](dl\.php\?[^"']+)["']`).FindStringSubmatch(string(body))
	if len(dlMatch) < 2 {
		return "", fmt.Errorf("dl.php link not found on fast-dl page")
	}

	rawDl := strings.ReplaceAll(dlMatch[1], "&amp;", "&")
	randBytes := make([]byte, 12)
	rand.Read(randBytes)
	hash := hex.EncodeToString(randBytes)

	randBytes8 := make([]byte, 8)
	rand.Read(randBytes8)
	cfs := hex.EncodeToString(randBytes8)

	prepareURL := fmt.Sprintf("https://fast-dl.one/dl/%s&prepare=1&hash=%s&cfs=%s", rawDl, hash, cfs)

	reqHeaders := map[string]string{
		"User-Agent":       headers["User-Agent"],
		"Accept":           "application/json",
		"Referer":          fastDlURL,
		"X-Requested-With": "XMLHttpRequest",
	}

	respBody, respCode, err := e.client.FastGet(ctx, prepareURL, reqHeaders, 512*1024)
	if err != nil || respCode != 200 {
		return "", fmt.Errorf("failed to call fast-dl prepare API (code %d): %v", respCode, err)
	}

	var data struct {
		OK  bool   `json:"ok"`
		URL string `json:"url"`
	}
	if err := json.Unmarshal(respBody, &data); err != nil {
		return "", fmt.Errorf("failed to decode fast-dl json: %v", err)
	}

	if !data.OK || data.URL == "" {
		return "", fmt.Errorf("fast-dl returned ok=false or empty url")
	}

	return data.URL, nil
}

func (e *VegaMoviesExtractor) resolveNexdriveStream(ctx context.Context, nexURL string) (string, error) {
	headers := map[string]string{
		"User-Agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36",
		"Referer":    "https://vegamoviess.actor/",
		"Accept":     "text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8",
	}

	body, code, err := e.client.FastGet(ctx, nexURL, headers, 1024*1024)
	if err != nil || code != 200 {
		return "", fmt.Errorf("failed to fetch nexdrive page: %v", err)
	}

	m := regexp.MustCompile(`https?://(?:www\.)?fast-dl\.[a-zA-Z0-9.-]+/dl/[a-zA-Z0-9_-]+`).FindString(string(body))
	if m != "" {
		return e.resolveFastDlStream(ctx, m)
	}

	return "", fmt.Errorf("no fast-dl link found on nexdrive page")
}

func (e *VegaMoviesExtractor) Extract(ctx context.Context, rawURL string) (*models.ExtractResponse, error) {
	cleanURL := strings.TrimSpace(rawURL)
	if cleanURL == "" {
		return nil, fmt.Errorf("empty url")
	}

	// ── Fast Path 1: Fast-DL direct link ──
	if strings.Contains(cleanURL, "fast-dl.") {
		playableURL, err := e.resolveFastDlStream(ctx, cleanURL)
		if err == nil && playableURL != "" {
			return &models.ExtractResponse{
				Success:     true,
				OriginalURL: cleanURL,
				PlayableURL: playableURL,
				Format:      "mp4",
				Title:       "VegaMovies Fast 10Gbps Stream",
				Category:    "VegaMovies",
			}, nil
		}
	}

	// ── Fast Path 2: Nexdrive direct link ──
	if strings.Contains(cleanURL, "nexdrive.") {
		playableURL, err := e.resolveNexdriveStream(ctx, cleanURL)
		if err == nil && playableURL != "" {
			return &models.ExtractResponse{
				Success:     true,
				OriginalURL: cleanURL,
				PlayableURL: playableURL,
				Format:      "mp4",
				Title:       "VegaMovies Fast 10Gbps Stream",
				Category:    "VegaMovies",
			}, nil
		}
	}

	headers := map[string]string{
		"User-Agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36",
		"Accept":     "text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8",
	}

	parsedURL, _ := url.Parse(cleanURL)

	// ── Fast Path: If rawURL is directly an episode token / playlist .txt resolve URL ──
	if parsedURL != nil && strings.Contains(parsedURL.Path, "/playlist/") && strings.HasSuffix(parsedURL.Path, ".txt") {
		key := parsedURL.Query().Get("key")
		ref := parsedURL.Query().Get("ref")
		hostDomain := parsedURL.Host
		if hostDomain == "" {
			hostDomain = "qixno442run.com"
		}
		if ref == "" {
			ref = fmt.Sprintf("https://%s/", hostDomain)
		}

		resolveURL := fmt.Sprintf("https://%s%s", hostDomain, parsedURL.Path)
		hc := &http.Client{Timeout: 10 * time.Second}
		resolveReq, err := http.NewRequestWithContext(ctx, "POST", resolveURL, nil)
		if err != nil {
			return nil, err
		}
		resolveReq.Header.Set("User-Agent", headers["User-Agent"])
		resolveReq.Header.Set("Referer", ref)
		resolveReq.Header.Set("Origin", "https://"+hostDomain)
		resolveReq.Header.Set("Content-Type", "application/x-www-form-urlencoded")
		if key != "" {
			resolveReq.Header.Set("X-CSRF-TOKEN", key)
		}

		rResp, err := hc.Do(resolveReq)
		if err != nil {
			return nil, fmt.Errorf("failed to resolve episode token: %v", err)
		}
		defer rResp.Body.Close()

		streamBody, err := io.ReadAll(rResp.Body)
		if err != nil {
			return nil, err
		}

		playableURL := strings.TrimSpace(string(streamBody))
		if !strings.HasPrefix(playableURL, "http") {
			return nil, fmt.Errorf("invalid episode stream resolved: %s", playableURL)
		}

		qualities := e.parseMasterM3u8Qualities(ctx, playableURL, hostDomain, headers["User-Agent"])

		return &models.ExtractResponse{
			Success:      true,
			OriginalURL:  cleanURL,
			PlayableURL:  playableURL,
			Format:       "m3u8",
			Title:        "VegaMovies Stream",
			Category:     "VegaMovies",
			Qualities:    qualities,
			Headers: map[string]string{
				"Referer": "https://" + hostDomain + "/",
			},
		}, nil
	}

	playerURL := ""
	title := "VegaMovies Stream"
	poster := ""

	// 1. If rawURL is already the player URL:
	if strings.Contains(cleanURL, "/play/") {
		playerURL = cleanURL
	} else {
		// Fetch VegaMovies HTML page
		body, code, err := e.client.FastGet(ctx, cleanURL, headers, 4*1024*1024)
		if err != nil || code != 200 {
			return nil, fmt.Errorf("failed to fetch vegamovies page: %v (code %d)", err, code)
		}
		htmlStr := string(body)

		// Extract page title
		if tMatch := regexp.MustCompile(`(?i)<title[^>]*>([^<]+)</title>`).FindStringSubmatch(htmlStr); len(tMatch) > 1 {
			title = strings.TrimSpace(tMatch[1])
			title = strings.TrimSuffix(title, " - Vegamovies")
			title = strings.TrimSuffix(title, " - vegamoviess.build")
			title = strings.TrimSuffix(title, " - vegamoviess.io")
		}

		// Extract poster
		if imgMatch := regexp.MustCompile(`(?i)<img[^>]+class=["'][^"']*blog-picture[^"']*["'][^>]+(?:data-src|src)=["']([^"']+)["']`).FindStringSubmatch(htmlStr); len(imgMatch) > 1 {
			poster = imgMatch[1]
		} else if imgMatch := regexp.MustCompile(`(?i)property=["']og:image["']\s+content=["']([^"']+)["']`).FindStringSubmatch(htmlStr); len(imgMatch) > 1 {
			poster = imgMatch[1]
		}

		// Check for Nexdrive / Fast-DL links on post page (vegamoviess.actor)
		nexMatches := regexp.MustCompile(`https?://nexdrive\.[a-zA-Z0-9.-]+/[a-zA-Z0-9_-]+/?`).FindAllString(htmlStr, -1)
		if len(nexMatches) > 0 {
			directStream, nErr := e.resolveNexdriveStream(ctx, nexMatches[0])
			if nErr == nil && directStream != "" {
				return &models.ExtractResponse{
					Success:      true,
					OriginalURL:  cleanURL,
					PlayableURL:  directStream,
					Format:       "mp4",
					Title:        title,
					ThumbnailURL: poster,
					Category:     "VegaMovies",
				}, nil
			}
		}

		// Extract IndStreamPlayerConfigs
		if cfgMatch := indStreamConfigRe.FindStringSubmatch(htmlStr); len(cfgMatch) > 1 {
			if srcMatch := indStreamSrcRe.FindStringSubmatch(cfgMatch[1]); len(srcMatch) > 1 {
				playerURL = fmt.Sprintf("https://slast430did.com/play/%s", srcMatch[1])
			}
		}

		// Fallback to direct src regex
		if playerURL == "" {
			if srcMatch := regexp.MustCompile(`(?i)(?:src|movie|cuid)\s*:\s*['"](tt\d+|[a-zA-Z0-9_-]{10,})['"]`).FindStringSubmatch(htmlStr); len(srcMatch) > 1 {
				playerURL = fmt.Sprintf("https://slast430did.com/play/%s", srcMatch[1])
			}
		}

		// Fallback to iframe src if not found
		if playerURL == "" {
			if iframeMatch := slastPlayIframeRe.FindStringSubmatch(htmlStr); len(iframeMatch) > 1 {
				playerURL = iframeMatch[0]
			}
		}
	}

	if playerURL == "" {
		return nil, fmt.Errorf("no stream player configuration found on page")
	}

	// 2. Fetch slast player page
	playerHeaders := map[string]string{
		"User-Agent": headers["User-Agent"],
		"Referer":    cleanURL,
		"Accept":     "text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8",
	}
	pBody, pCode, err := e.client.FastGet(ctx, playerURL, playerHeaders, 1024*1024)
	if err != nil || pCode != 200 {
		return nil, fmt.Errorf("failed to load stream player page: %v (code %d)", err, pCode)
	}
	pHTML := string(pBody)

	// 3. Extract HDVBPlayer JSON configuration
	var rawJSON string
	if m := hdvbP3Re.FindStringSubmatch(pHTML); len(m) > 1 {
		rawJSON = m[1]
	} else if m := hdvbPlayerRe.FindStringSubmatch(pHTML); len(m) > 1 {
		rawJSON = m[1]
	}

	if rawJSON == "" {
		return nil, fmt.Errorf("hdvb player configuration not found in player page")
	}

	var hdvbConfig struct {
		File string `json:"file"`
		Key  string `json:"key"`
		Host string `json:"host"`
		Href string `json:"href"`
	}
	if err := json.Unmarshal([]byte(rawJSON), &hdvbConfig); err != nil {
		return nil, fmt.Errorf("failed to parse hdvb config: %v", err)
	}

	hostDomain := "qixno442run.com"
	if hdvbConfig.Href != "" {
		hostDomain = strings.TrimSpace(hdvbConfig.Href)
	}

	fileURL := hdvbConfig.File
	if !strings.HasPrefix(fileURL, "http") {
		fileURL = fmt.Sprintf("https://%s%s", hostDomain, fileURL)
	} else {
		if uParsed, err := url.Parse(fileURL); err == nil && uParsed.Host != "" {
			hostDomain = uParsed.Host
		}
	}

	// 4. POST to fetch playlist
	playlistReq, err := http.NewRequestWithContext(ctx, "POST", fileURL, nil)
	if err != nil {
		return nil, err
	}
	playlistReq.Header.Set("User-Agent", headers["User-Agent"])
	playlistReq.Header.Set("Referer", playerURL)
	playlistReq.Header.Set("Origin", "https://"+hostDomain)
	playlistReq.Header.Set("Content-Type", "application/x-www-form-urlencoded")
	playlistReq.Header.Set("X-CSRF-TOKEN", hdvbConfig.Key)

	hc := &http.Client{Timeout: 10 * time.Second}
	plResp, err := hc.Do(playlistReq)
	if err != nil {
		return nil, fmt.Errorf("failed to fetch playlist: %v", err)
	}
	defer plResp.Body.Close()

	plData, err := io.ReadAll(plResp.Body)
	if err != nil {
		return nil, err
	}

	// 5. Parse Seasons and Episodes hierarchy
	var plArray []interface{}
	var seasons []models.VegaSeason
	fileToken := ""

	if err := json.Unmarshal(plData, &plArray); err == nil && len(plArray) > 0 {
		seasons = e.parseSeasons(plArray, hdvbConfig.Key, hostDomain, playerURL)
		// Check if user requested a specific episode via query params
		targetToken := ""
		if parsedURL != nil {
			targetToken = parsedURL.Query().Get("token")
		}
		if targetToken != "" {
			fileToken = targetToken
		} else {
			fileToken = findFirstFileToken(plArray)
		}
	} else {
		// Could be raw string
		fileToken = strings.TrimSpace(string(plData))
	}

	if fileToken == "" {
		return nil, fmt.Errorf("could not locate playable token in playlist")
	}

	// Clean token prefix (strip leading ~ or #)
	tokenClean := strings.TrimPrefix(strings.TrimPrefix(fileToken, "~"), "#")
	resolveURL := fmt.Sprintf("https://%s/playlist/%s.txt", hostDomain, tokenClean)

	// 6. POST to resolve final stream URL
	resolveReq, err := http.NewRequestWithContext(ctx, "POST", resolveURL, nil)
	if err != nil {
		return nil, err
	}
	resolveReq.Header.Set("User-Agent", headers["User-Agent"])
	resolveReq.Header.Set("Referer", playerURL)
	resolveReq.Header.Set("Origin", "https://"+hostDomain)
	resolveReq.Header.Set("Content-Type", "application/x-www-form-urlencoded")
	resolveReq.Header.Set("X-CSRF-TOKEN", hdvbConfig.Key)

	rResp, err := hc.Do(resolveReq)
	if err != nil {
		return nil, fmt.Errorf("failed to resolve stream: %v", err)
	}
	defer rResp.Body.Close()

	streamBody, err := io.ReadAll(rResp.Body)
	if err != nil {
		return nil, err
	}

	playableURL := strings.TrimSpace(string(streamBody))
	if !strings.HasPrefix(playableURL, "http") {
		return nil, fmt.Errorf("invalid stream url resolved: %s", playableURL)
	}

	// 7. Parse available qualities from master m3u8
	qualities := e.parseMasterM3u8Qualities(ctx, playableURL, hostDomain, headers["User-Agent"])

	return &models.ExtractResponse{
		Success:      true,
		OriginalURL:  cleanURL,
		PlayableURL:  playableURL,
		Format:       "m3u8",
		Title:        title,
		ThumbnailURL: poster,
		Category:     "VegaMovies",
		Qualities:    qualities,
		Seasons:      seasons,
		Headers: map[string]string{
			"Referer": "https://" + hostDomain + "/",
		},
	}, nil
}

func (e *VegaMoviesExtractor) parseMasterM3u8Qualities(ctx context.Context, playableURL, hostDomain, userAgent string) map[string]string {
	qualities := make(map[string]string)
	qualities["Auto"] = playableURL

	m3u8Body, mCode, mErr := e.client.FastGet(ctx, playableURL, map[string]string{
		"User-Agent": userAgent,
		"Referer":    "https://" + hostDomain + "/",
	}, 128*1024)

	if mErr == nil && mCode == 200 {
		baseURLParsed, _ := url.Parse(playableURL)
		lines := strings.Split(string(m3u8Body), "\n")
		var currentRes string
		for _, line := range lines {
			line = strings.TrimSpace(line)
			if strings.HasPrefix(line, "#EXT-X-STREAM-INF:") {
				if strings.Contains(line, "1920x1080") {
					currentRes = "1080p"
				} else if strings.Contains(line, "1280x720") {
					currentRes = "720p"
				} else if strings.Contains(line, "858x482") || strings.Contains(line, "854x480") || strings.Contains(line, "640x480") {
					currentRes = "480p"
				} else if strings.Contains(line, "640x358") || strings.Contains(line, "640x360") {
					currentRes = "360p"
				} else {
					currentRes = "HD"
				}
			} else if strings.HasSuffix(line, ".m3u8") && currentRes != "" {
				subURL := line
				if baseURLParsed != nil {
					if relURL, err := baseURLParsed.Parse(line); err == nil {
						subURL = relURL.String()
					}
				}
				qualities[currentRes] = subURL
				currentRes = ""
			}
		}
	}
	return qualities
}

func (e *VegaMoviesExtractor) parseSeasons(plArray []interface{}, key, hostDomain, playerURL string) []models.VegaSeason {
	var seasons []models.VegaSeason

	for _, item := range plArray {
		sMap, ok := item.(map[string]interface{})
		if !ok {
			continue
		}

		rawFolder, hasFolder := sMap["folder"]
		if !hasFolder {
			continue
		}

		folderList, ok := rawFolder.([]interface{})
		if !ok || len(folderList) == 0 {
			continue
		}

		sTitle := fmt.Sprintf("%v", sMap["title"])
		sId := fmt.Sprintf("%v", sMap["id"])
		if sTitle == "" || sTitle == "<nil>" {
			sTitle = fmt.Sprintf("Season %s", sId)
		}

		var episodes []models.VegaEpisode
		for _, epItem := range folderList {
			epMap, ok := epItem.(map[string]interface{})
			if !ok {
				continue
			}

			epNum := fmt.Sprintf("%v", epMap["episode"])
			epTitle := fmt.Sprintf("%v", epMap["title"])
			if epTitle == "" || epTitle == "<nil>" {
				epTitle = fmt.Sprintf("Episode %s", epNum)
			}

			epFile := ""
			// Check nested folder in episode
			if subFolder, ok := epMap["folder"].([]interface{}); ok && len(subFolder) > 0 {
				for _, subItem := range subFolder {
					if subMap, ok := subItem.(map[string]interface{}); ok {
						if f, ok := subMap["file"].(string); ok && f != "" {
							epFile = f
							break
						}
					}
				}
			}
			if epFile == "" {
				if f, ok := epMap["file"].(string); ok && f != "" {
					epFile = f
				}
			}

			tokenClean := strings.TrimPrefix(strings.TrimPrefix(epFile, "~"), "#")
			// Create direct endpoint URL so client or player can play this episode seamlessly
			playableURL := fmt.Sprintf("https://%s/playlist/%s.txt?key=%s&ref=%s", hostDomain, tokenClean, url.QueryEscape(key), url.QueryEscape(playerURL))

			episodes = append(episodes, models.VegaEpisode{
				SeasonNumber:  sId,
				EpisodeNumber: epNum,
				Title:         epTitle,
				FileToken:     epFile,
				PlayableURL:   playableURL,
			})
		}

		if len(episodes) > 0 {
			seasons = append(seasons, models.VegaSeason{
				SeasonNumber: sId,
				Title:        sTitle,
				Episodes:     episodes,
			})
		}
	}

	return seasons
}

func findFirstFileToken(v interface{}) string {
	switch val := v.(type) {
	case []interface{}:
		for _, item := range val {
			if token := findFirstFileToken(item); token != "" {
				return token
			}
		}
	case map[string]interface{}:
		if file, ok := val["file"].(string); ok && file != "" {
			return file
		}
		if folder, ok := val["folder"]; ok {
			if token := findFirstFileToken(folder); token != "" {
				return token
			}
		}
	}
	return ""
}
