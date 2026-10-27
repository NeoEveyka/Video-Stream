package sites

import (
	"context"
	"encoding/json"
	"fmt"
	"net/url"
	"regexp"
	"strings"
	"time"
	"url-video-stream-server/internal/httpx"
	"url-video-stream-server/internal/models"
)

var (
	framexMovieRe   = regexp.MustCompile(`(?i)(?:/embed/movie/|/movie/|framextv_movie_|[?&](?:id|tmdb|tmdb_id)=)(\d+)`)
	framexTvRe      = regexp.MustCompile(`(?i)(?:/embed/tv/|/tv/|framextv_tv_)(\d+)(?:/(\d+))?(?:/(\d+))?`)
	framexSeasonRe  = regexp.MustCompile(`(?i)[?&](?:season|s)=(\d+)`)
	framexEpisodeRe = regexp.MustCompile(`(?i)[?&](?:episode|ep|e)=(\d+)`)
	framexGenericId = regexp.MustCompile(`(?i)framextv_(\d+)(?:_(\d+)_(\d+))?`)
)

// FrameXTV API Hosts with multi-region CDN redundancy (fastest online hosts first)
var framexApiHosts = []string{
	"https://api.framextv.cc",
	"https://api.framextv.tech",
	"https://api.framextv.pro",
	"https://api.framextv.xyz",
}

type FrameXTVExtractor struct {
	client *httpx.Client
}

func NewFrameXTVExtractor() *FrameXTVExtractor {
	return &FrameXTVExtractor{
		client: httpx.DefaultClient,
	}
}

func (e *FrameXTVExtractor) Name() string {
	return "framextv"
}

func (e *FrameXTVExtractor) Domains() []string {
	return []string{
		"framextv.cc",
		"framextv.xyz",
		"framextv.tech",
		"framextv.pro",
		"api.framextv.xyz",
		"api.framextv.cc",
		"api.framextv.tech",
		"api.framextv.pro",
		"framextv",
	}
}

func (e *FrameXTVExtractor) IsMatch(rawURL string) bool {
	lower := strings.ToLower(rawURL)
	return strings.Contains(lower, "framextv") ||
		strings.Contains(lower, "framex") ||
		strings.HasPrefix(lower, "framextv://")
}

func (e *FrameXTVExtractor) Extract(ctx context.Context, rawURL string) (*models.ExtractResponse, error) {
	cleanURL := strings.TrimSpace(rawURL)
	if cleanURL == "" {
		return nil, fmt.Errorf("empty FrameXTV URL")
	}

	lower := strings.ToLower(cleanURL)
	isTV := strings.Contains(lower, "/tv/") ||
		strings.Contains(lower, "type=tv") ||
		strings.Contains(lower, "media_type=tv") ||
		strings.Contains(lower, "framextv_tv_")

	// If explicit movie path/type, force isTV = false
	if strings.Contains(lower, "/embed/movie/") || strings.Contains(lower, "/movie/") || strings.Contains(lower, "type=movie") || strings.Contains(lower, "media_type=movie") {
		isTV = false
	}

	tmdbID := ""
	season := "1"
	episode := "1"
	provider := ""
	customTitle := ""
	customThumb := ""

	// Parse query params if valid URL
	if parsed, err := url.Parse(cleanURL); err == nil {
		q := parsed.Query()
		if id := q.Get("id"); id != "" {
			tmdbID = id
		} else if tmdb := q.Get("tmdb"); tmdb != "" {
			tmdbID = tmdb
		} else if tmdbId := q.Get("tmdb_id"); tmdbId != "" {
			tmdbID = tmdbId
		}

		if t := strings.ToLower(q.Get("type")); t == "tv" {
			isTV = true
		} else if t == "movie" {
			isTV = false
		} else if mt := strings.ToLower(q.Get("media_type")); mt == "tv" {
			isTV = true
		} else if mt == "movie" {
			isTV = false
		}

		if s := q.Get("season"); s != "" {
			season = s
			isTV = true
		} else if s := q.Get("s"); s != "" {
			season = s
			isTV = true
		}

		if ep := q.Get("episode"); ep != "" {
			episode = ep
			isTV = true
		} else if ep := q.Get("ep"); ep != "" {
			episode = ep
			isTV = true
		}

		if p := q.Get("provider"); p != "" {
			provider = p
		} else if p := q.Get("server"); p != "" {
			provider = p
		}

		if t := q.Get("title"); t != "" {
			customTitle = t
		}
		if th := q.Get("thumb"); th != "" {
			customThumb = th
		} else if th := q.Get("thumbnail"); th != "" {
			customThumb = th
		}
	}

	// Regex matching if query param wasn't explicit
	if tmdbID == "" {
		if m := framexTvRe.FindStringSubmatch(cleanURL); len(m) > 1 {
			isTV = true
			tmdbID = m[1]
			if len(m) > 2 && m[2] != "" {
				season = m[2]
			}
			if len(m) > 3 && m[3] != "" {
				episode = m[3]
			}
		} else if m := framexMovieRe.FindStringSubmatch(cleanURL); len(m) > 1 {
			isTV = false
			tmdbID = m[1]
		} else if m := framexGenericId.FindStringSubmatch(cleanURL); len(m) > 1 {
			tmdbID = m[1]
			if len(m) > 2 && m[2] != "" {
				season = m[2]
				isTV = true
			}
			if len(m) > 3 && m[3] != "" {
				episode = m[3]
				isTV = true
			}
		}
	}

	if tmdbID == "" {
		return nil, fmt.Errorf("could not extract TMDB ID from FrameXTV URL: %s", cleanURL)
	}

	// Double check season/episode regex
	if isTV {
		if m := framexSeasonRe.FindStringSubmatch(cleanURL); len(m) > 1 {
			season = m[1]
		}
		if m := framexEpisodeRe.FindStringSubmatch(cleanURL); len(m) > 1 {
			episode = m[1]
		}
	}

	headers := map[string]string{
		"User-Agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36",
		"Referer":    "https://framextv.cc/",
		"Origin":     "https://framextv.cc",
		"Accept":     "application/json, text/plain, */*",
	}

	// Strategy 1: Targeted provider query if requested
	if provider != "" {
		pCtx, pCancel := context.WithTimeout(ctx, 2500*time.Millisecond)
		resp, err := e.queryApiHosts(pCtx, tmdbID, isTV, season, episode, provider, headers, cleanURL, customTitle, customThumb)
		pCancel()
		if err == nil && resp != nil && resp.Success && resp.PlayableURL != "" {
			return resp, nil
		}
	}

	// Strategy 2: Universal cluster probe (provider="") - FrameXTV cluster races all online engines
	// and returns the fastest verified stream in 200-400ms!
	resp, err := e.queryApiHosts(ctx, tmdbID, isTV, season, episode, "", headers, cleanURL, customTitle, customThumb)
	if err == nil && resp != nil && resp.Success && resp.PlayableURL != "" {
		return resp, nil
	}

	// Strategy 3: Dedicated fallbacks
	fallbacks := []string{"titan", "bowler", "giant", "royal_champion", "executioner"}
	for _, prov := range fallbacks {
		if prov == provider {
			continue // Already tried
		}
		fCtx, fCancel := context.WithTimeout(ctx, 2*time.Second)
		fbResp, fbErr := e.queryApiHosts(fCtx, tmdbID, isTV, season, episode, prov, headers, cleanURL, customTitle, customThumb)
		fCancel()
		if fbErr == nil && fbResp != nil && fbResp.Success && fbResp.PlayableURL != "" {
			return fbResp, nil
		}
	}

	return nil, fmt.Errorf("failed to extract playable stream from FrameXTV for TMDB ID: %s", tmdbID)
}

func (e *FrameXTVExtractor) queryApiHosts(
	ctx context.Context,
	tmdbID string,
	isTV bool,
	season, episode, provider string,
	headers map[string]string,
	originalURL string,
	customTitle string,
	customThumb string,
) (*models.ExtractResponse, error) {
	// Construct candidate requests across all redundant API hosts
	var candidates []httpx.CandidateRequest
	mediaTypeParam := "type=movie"
	if isTV {
		mediaTypeParam = "type=tv"
	}

	for _, host := range framexApiHosts {
		var reqURL string
		if isTV {
			if provider != "" {
				reqURL = fmt.Sprintf("%s/api/stream?id=%s&%s&season=%s&episode=%s&provider=%s", host, tmdbID, mediaTypeParam, season, episode, url.QueryEscape(provider))
			} else {
				reqURL = fmt.Sprintf("%s/api/stream?id=%s&%s&season=%s&episode=%s", host, tmdbID, mediaTypeParam, season, episode)
			}
		} else {
			if provider != "" {
				reqURL = fmt.Sprintf("%s/api/stream?id=%s&%s&provider=%s", host, tmdbID, mediaTypeParam, url.QueryEscape(provider))
			} else {
				reqURL = fmt.Sprintf("%s/api/stream?id=%s&%s", host, tmdbID, mediaTypeParam)
			}
		}

		candidates = append(candidates, httpx.CandidateRequest{
			URL:     reqURL,
			Headers: headers,
		})
	}

	// Race all candidate hosts concurrently
	raceCtx, cancel := context.WithTimeout(ctx, 3500*time.Millisecond)
	defer cancel()

	result, err := e.client.RaceFetch(raceCtx, candidates, func(code int, body []byte) bool {
		return code == 200 && (strings.Contains(string(body), `"success":true`) || strings.Contains(string(body), `"sources":`))
	})

	if err != nil || result == nil || len(result.Body) == 0 {
		return nil, fmt.Errorf("all FrameXTV API hosts failed or timed out")
	}

	// Parse JSON payload
	return e.parseApiResponse(result.Body, tmdbID, isTV, season, episode, originalURL, customTitle, customThumb)
}

type framexApiSource struct {
	URL         string `json:"url"`
	Server      string `json:"server"`
	Quality     string `json:"quality"`
	Type        string `json:"type"`
	AudioTracks []struct {
		Label    string `json:"label"`
		Language string `json:"language"`
		ID       string `json:"id"`
		Default  bool   `json:"default"`
	} `json:"audioTracks"`
}

type framexApiSubtitle struct {
	Label string `json:"label"`
	Lang  string `json:"lang"`
	URL   string `json:"url"`
}

type framexApiResponse struct {
	Success   bool                `json:"success"`
	Sources   []framexApiSource   `json:"sources"`
	Subtitles []framexApiSubtitle `json:"subtitles"`
}

func (e *FrameXTVExtractor) parseApiResponse(
	body []byte,
	tmdbID string,
	isTV bool,
	season, episode string,
	originalURL string,
	customTitle string,
	customThumb string,
) (*models.ExtractResponse, error) {
	var data framexApiResponse
	if err := json.Unmarshal(body, &data); err != nil {
		return nil, fmt.Errorf("invalid FrameXTV JSON response: %w", err)
	}

	if !data.Success || len(data.Sources) == 0 {
		return nil, fmt.Errorf("FrameXTV returned no playable sources")
	}

	qualities := make(map[string]string)
	var audioTracks []models.AudioTrack
	seenLangs := make(map[string]bool)
	seenQualities := make(map[string]bool)

	var validSources []framexApiSource

	for _, src := range data.Sources {
		rawURL := strings.TrimSpace(src.URL)
		if rawURL == "" {
			continue
		}
		rawLower := strings.ToLower(rawURL)
		// Filter obvious spam/ad video links
		if strings.Contains(rawLower, "bigtits") ||
			strings.Contains(rawLower, "ad_promo") ||
			strings.Contains(rawLower, "banner_click") {
			continue
		}

		server := src.Server
		if server == "" {
			server = "Default Server"
		}
		qualityRaw := src.Quality
		if qualityRaw == "" {
			qualityRaw = "Auto"
		}
		srcType := strings.ToUpper(src.Type)
		if srcType == "" {
			srcType = "HLS"
		}

		validSources = append(validSources, src)

		// Language detection
		detectedLang := ""
		cleanResolution := qualityRaw
		if strings.Contains(qualityRaw, "|") {
			parts := strings.Split(qualityRaw, "|")
			cleanResolution = strings.TrimSpace(parts[0])
			detectedLang = strings.TrimSpace(parts[1])
		} else {
			reLang := regexp.MustCompile(`(?i)\((English|Hindi|Telugu|Tamil|Kannada|Malayalam|Bengali|Spanish|French|German)\)`)
			if m := reLang.FindStringSubmatch(server); len(m) > 1 {
				detectedLang = m[1]
			}
		}

		// Parse internal audio tracks array if available (e.g. Giant XI)
		if len(src.AudioTracks) > 0 {
			for _, at := range src.AudioTracks {
				aLang := at.Language
				if aLang == "" {
					aLang = at.Label
				}
				if aLang != "" {
					formatted := formatLangName(aLang)
					uniqueKey := fmt.Sprintf("%s-%s", formatted, at.ID)
					if !seenLangs[uniqueKey] {
						seenLangs[uniqueKey] = true
						isDef := at.Default || strings.Contains(strings.ToLower(aLang), "hin") || strings.Contains(strings.ToLower(aLang), "eng")
						audioTracks = append(audioTracks, models.AudioTrack{
							Label:    formatted,
							Language: aLang,
							URL:      rawURL,
							TrackID:  at.ID,
							Default:  isDef,
						})
					}
				}
			}
		} else if detectedLang != "" {
			formatted := formatLangName(detectedLang)
			if !seenLangs[formatted] {
				seenLangs[formatted] = true
				isDef := strings.Contains(strings.ToLower(detectedLang), "hin") || strings.Contains(strings.ToLower(detectedLang), "eng")
				audioTracks = append(audioTracks, models.AudioTrack{
					Label:    fmt.Sprintf("%s (%s)", formatted, cleanResolution),
					Language: detectedLang,
					URL:      rawURL,
					Default:  isDef,
				})
			}
		}

		// Resolution formatting
		qLower := strings.ToLower(cleanResolution)
		var qKey string
		if strings.Contains(qLower, "1080") {
			qKey = "1080p (Full HD)"
		} else if strings.Contains(qLower, "720") {
			qKey = "720p (HD)"
		} else if strings.Contains(qLower, "480") {
			qKey = "480p (SD)"
		} else if strings.Contains(qLower, "360") {
			qKey = "360p (Data Saver)"
		} else if strings.Contains(qLower, "4k") || strings.Contains(qLower, "2160") {
			qKey = "4K (Ultra HD)"
		} else {
			qKey = fmt.Sprintf("%s (%s)", cleanResolution, srcType)
		}

		if detectedLang != "" {
			qKey = fmt.Sprintf("%s - %s", qKey, formatLangName(detectedLang))
		} else if qualities[qKey] != "" {
			qKey = fmt.Sprintf("%s (%s)", qKey, server)
		}

		if !seenQualities[qKey] {
			seenQualities[qKey] = true
			qualities[qKey] = rawURL
		}
	}

	if len(validSources) == 0 {
		return nil, fmt.Errorf("no valid streams found in FrameXTV response")
	}

	// Parse Subtitles
	subtitles := make(map[string]string)
	var subtitleTracks []models.SubtitleTrack
	for i, sub := range data.Subtitles {
		subURL := strings.TrimSpace(sub.URL)
		if subURL == "" {
			continue
		}
		label := sub.Label
		if label == "" {
			label = sub.Lang
		}
		if label == "" {
			label = fmt.Sprintf("Subtitle %d", i+1)
		}
		label = strings.TrimPrefix(label, "Subtitles • ")
		label = strings.TrimSpace(label)

		subtitles[label] = subURL
		subtitleTracks = append(subtitleTracks, models.SubtitleTrack{
			Label:    label,
			Language: sub.Lang,
			URL:      subURL,
			Format:   "vtt",
		})
	}

	// Choose best primary stream with intelligent scoring:
	// Prioritize 1080p, 720p, Hindi/English audio, or high-performance Titan Direct MP4
	var chosen framexApiSource
	bestScore := -999

	for _, s := range validSources {
		score := 0
		q := strings.ToLower(s.Quality)
		srv := strings.ToLower(s.Server)
		u := strings.ToLower(s.URL)

		if strings.Contains(q, "1080") || strings.Contains(srv, "1080") {
			score += 50
		} else if strings.Contains(q, "720") || strings.Contains(srv, "720") {
			score += 40
		} else if strings.Contains(q, "4k") || strings.Contains(q, "2160") {
			score += 45
		} else if strings.Contains(q, "480") || strings.Contains(srv, "480") {
			score += 20
		} else if strings.Contains(q, "dcloud") {
			score -= 50
		}

		if strings.Contains(q, "hindi") || strings.Contains(srv, "hindi") {
			score += 35
		} else if strings.Contains(q, "english") || strings.Contains(srv, "english") {
			score += 30
		}

		if strings.Contains(srv, "titan") || strings.Contains(u, ".mp4") {
			score += 25
		}

		if score > bestScore {
			bestScore = score
			chosen = s
		}
	}
	if chosen.URL == "" && len(validSources) > 0 {
		chosen = validSources[0]
	}

	// Title & Thumbnail resolution
	title := customTitle
	if title == "" {
		if isTV {
			title = fmt.Sprintf("FrameXTV TV S%02sE%02s (TMDB %s)", season, episode, tmdbID)
		} else {
			title = fmt.Sprintf("FrameXTV Movie (TMDB %s)", tmdbID)
		}
	}
	category := "Movies"
	if isTV {
		category = "Series"
	}

	format := "m3u8"
	if strings.Contains(strings.ToLower(chosen.URL), ".mp4") {
		format = "mp4"
	}

	return &models.ExtractResponse{
		Success:        true,
		OriginalURL:    originalURL,
		PlayableURL:    chosen.URL,
		Format:         format,
		Title:          title,
		ThumbnailURL:   customThumb,
		Category:       category,
		Qualities:      qualities,
		AudioTracks:    audioTracks,
		Subtitles:      subtitles,
		SubtitleTracks: subtitleTracks,
		NeedsProxy:     true, // Proxy guarantees Referer https://framextv.cc/ and bypasses ISP blocks
		Headers: map[string]string{
			"Referer":    "https://framextv.cc/",
			"Origin":     "https://framextv.cc",
			"User-Agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36",
		},
		Message: "FrameXTV stream extracted via Go Engine ⚡",
	}, nil
}

func formatLangName(raw string) string {
	lower := strings.ToLower(strings.TrimSpace(raw))
	switch lower {
	case "hindi", "hin", "hi":
		return "Hindi (हिन्दी)"
	case "english", "eng", "en":
		return "English"
	case "telugu", "tel", "te":
		return "Telugu (తెలుగు)"
	case "tamil", "tam", "ta":
		return "Tamil (தமிழ்)"
	case "kannada", "kan", "kn":
		return "Kannada (ಕನ್ನಡ)"
	case "malayalam", "mal", "ml":
		return "Malayalam (മലയാളം)"
	case "bengali", "ben", "bn":
		return "Bengali (বাংলা)"
	case "marathi", "mar", "mr":
		return "Marathi (मराठी)"
	case "gujarati", "guj", "gu":
		return "Gujarati (ગુજરાતી)"
	case "punjabi", "pan", "pa":
		return "Punjabi (ਪੰਜਾਬੀ)"
	case "spanish", "spa", "es":
		return "Spanish (Español)"
	case "french", "fre", "fr":
		return "French (Français)"
	case "german", "ger", "de":
		return "German (Deutsch)"
	case "japanese", "jpn", "ja":
		return "Japanese (日本語)"
	case "korean", "kor", "ko":
		return "Korean (한국어)"
	default:
		if len(raw) > 0 {
			return strings.ToUpper(raw[:1]) + raw[1:]
		}
		return "Audio Track"
	}
}
