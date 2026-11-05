package sites

import (
	"context"
	"fmt"
	"net/url"
	"regexp"
	"strings"
	"time"
	"url-video-stream-server/internal/httpx"
	"url-video-stream-server/internal/models"
)

var (
	wowMovieIdRe = regexp.MustCompile(`(?i)(?:/movie/|/tv/|/embed/movie/|/embed/tv/|[?&](?:id|tmdb|tmdb_id)=)(\d+)`)
	wowSeasonRe  = regexp.MustCompile(`(?i)[?&](?:season|s)=(\d+)|/tv/\d+/(\d+)`)
	wowEpisodeRe = regexp.MustCompile(`(?i)[?&](?:episode|ep|e)=(\d+)|/tv/\d+/\d+/(\d+)`)
)

type WowMovieExtractor struct {
	client *httpx.Client
}

func NewWowMovieExtractor() *WowMovieExtractor {
	return &WowMovieExtractor{
		client: httpx.DefaultClient,
	}
}

func (e *WowMovieExtractor) Name() string {
	return "wowmovie"
}

func (e *WowMovieExtractor) Domains() []string {
	return []string{
		"wowmovie.in",
		"www.wowmovie.in",
		"wowmovie.online",
		"www.wowmovie.online",
		"ultrashow.club",
		"p.ultrashow.club",
		"nxsha.space",
		"modiplay.xyz",
		"rozgarlelo.modiplay.xyz",
		"vidout.pages.dev",
		"fmov.my",
		"bingr.one",
		"vidbolt.xyz",
		"vidrift.net",
	}
}

func (e *WowMovieExtractor) IsMatch(rawURL string) bool {
	lower := strings.ToLower(rawURL)
	return strings.Contains(lower, "wowmovie") ||
		strings.Contains(lower, "ultrashow.club") ||
		strings.Contains(lower, "nxsha.space") ||
		strings.Contains(lower, "modiplay.xyz") ||
		strings.Contains(lower, "vidout.pages.dev") ||
		strings.Contains(lower, "fmov.my") ||
		strings.Contains(lower, "bingr.one") ||
		strings.Contains(lower, "vidbolt.xyz") ||
		strings.Contains(lower, "vidrift.net")
}

func (e *WowMovieExtractor) Extract(ctx context.Context, rawURL string) (*models.ExtractResponse, error) {
	cleanURL := strings.TrimSpace(rawURL)
	if cleanURL == "" {
		return nil, fmt.Errorf("empty WowMovie URL")
	}

	lower := strings.ToLower(cleanURL)
	isTV := strings.Contains(lower, "/tv/") ||
		strings.Contains(lower, "type=series") ||
		strings.Contains(lower, "type=tv")

	tmdbID := ""
	season := "1"
	episode := "1"

	if parsed, err := url.Parse(cleanURL); err == nil {
		q := parsed.Query()
		if id := q.Get("tmdb_id"); id != "" {
			tmdbID = id
		} else if id := q.Get("id"); id != "" {
			tmdbID = id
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
		} else if ep := q.Get("e"); ep != "" {
			episode = ep
			isTV = true
		}
	}

	if tmdbID == "" {
		if m := wowMovieIdRe.FindStringSubmatch(cleanURL); len(m) > 1 {
			tmdbID = m[1]
		}
	}

	if isTV {
		if m := wowSeasonRe.FindStringSubmatch(cleanURL); len(m) > 1 {
			for i := 1; i < len(m); i++ {
				if m[i] != "" {
					season = m[i]
					break
				}
			}
		}
		if m := wowEpisodeRe.FindStringSubmatch(cleanURL); len(m) > 1 {
			for i := 1; i < len(m); i++ {
				if m[i] != "" {
					episode = m[i]
					break
				}
			}
		}
	}

	if tmdbID == "" {
		// Return original URL with headers if TMDB ID cannot be parsed
		return &models.ExtractResponse{
			Success:     true,
			OriginalURL: cleanURL,
			PlayableURL: cleanURL,
			Title:       "WowMovie Stream",
			Category:    "Movies",
			Headers: map[string]string{
				"Referer":    "https://www.wowmovie.in/",
				"User-Agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36",
			},
		}, nil
	}

	// Probe FrameXTV cluster for direct high-speed HLS/MP4 streams
	framexExt := NewFrameXTVExtractor()
	probeURL := fmt.Sprintf("https://framextv.cc/embed/%s/%s", "movie", tmdbID)
	if isTV {
		probeURL = fmt.Sprintf("https://framextv.cc/embed/tv/%s/%s/%s", tmdbID, season, episode)
	}

	pCtx, pCancel := context.WithTimeout(ctx, 3500*time.Millisecond)
	defer pCancel()

	if fxResp, err := framexExt.Extract(pCtx, probeURL); err == nil && fxResp != nil && fxResp.Success && fxResp.PlayableURL != "" {
		return fxResp, nil
	}

	// Fallback to high-speed embed player
	title := fmt.Sprintf("WowMovie (%s)", tmdbID)
	category := "Movies"
	if isTV {
		title = fmt.Sprintf("WowMovie TV (S%sE%s)", season, episode)
		category = "Series"
	}

	return &models.ExtractResponse{
		Success:     true,
		OriginalURL: cleanURL,
		PlayableURL: cleanURL,
		Title:       title,
		Category:    category,
		Headers: map[string]string{
			"Referer":    "https://www.wowmovie.in/",
			"User-Agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36",
		},
	}, nil
}
