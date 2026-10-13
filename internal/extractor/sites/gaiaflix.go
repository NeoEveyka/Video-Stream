package sites

import (
	"context"
	"encoding/base64"
	"encoding/json"
	"fmt"
	"regexp"
	"strings"
	"url-video-stream-server/internal/httpx"
	"url-video-stream-server/internal/models"
)

var (
	gaiaTmdbIdRe  = regexp.MustCompile(`(?i)(?:[?&](?:id|tmdb_id|tmdb)=|/(?:movie|tv|embed/movie|embed/tv)/)(\d+)`)
	gaiaSeasonRe  = regexp.MustCompile(`(?i)(?:[?&](?:s|season)=|/tv/\d+/|/embed/tv/\d+/)(\d+)`)
	gaiaEpisodeRe = regexp.MustCompile(`(?i)(?:[?&](?:ep|episode)=|/tv/\d+/\d+/|/embed/tv/\d+/\d+/)(\d+)`)
)

type GaiaFlixExtractor struct {
	client *httpx.Client
}

func NewGaiaFlixExtractor() *GaiaFlixExtractor {
	return &GaiaFlixExtractor{
		client: httpx.DefaultClient,
	}
}

func (e *GaiaFlixExtractor) Name() string {
	return "gaiaflix"
}

func (e *GaiaFlixExtractor) Domains() []string {
	return []string{
		"gaiaflix.live", "gaiaflix.xyz", "vidstuck.xyz", "vidnest.fun", "gaiaflix",
	}
}

func (e *GaiaFlixExtractor) IsMatch(rawURL string) bool {
	lower := strings.ToLower(rawURL)
	return strings.Contains(lower, "gaiaflix") ||
		strings.Contains(lower, "vidstuck") ||
		strings.Contains(lower, "vidnest")
}

func (e *GaiaFlixExtractor) Extract(ctx context.Context, rawURL string) (*models.ExtractResponse, error) {
	cleanURL := strings.TrimSpace(rawURL)
	if cleanURL == "" {
		return nil, fmt.Errorf("empty url")
	}

	lower := strings.ToLower(cleanURL)
	mediaType := "movie"
	if strings.Contains(lower, "/tv/") || strings.Contains(lower, "media_type=tv") || strings.Contains(lower, "type=tv") {
		mediaType = "tv"
	}

	tmdbID := ""
	if m := gaiaTmdbIdRe.FindStringSubmatch(cleanURL); len(m) > 1 {
		tmdbID = m[1]
	}

	season := "1"
	if m := gaiaSeasonRe.FindStringSubmatch(cleanURL); len(m) > 1 {
		season = m[1]
	}

	episode := "1"
	if m := gaiaEpisodeRe.FindStringSubmatch(cleanURL); len(m) > 1 {
		episode = m[1]
	}

	if tmdbID == "" {
		return nil, fmt.Errorf("could not detect TMDB ID from gaiaflix url: %s", cleanURL)
	}

	// Strategy 1: Direct Aether HLS Master (for movies)
	if mediaType == "movie" {
		if resp, err := e.extractMovieHLS(ctx, tmdbID); err == nil && resp != nil {
			return resp, nil
		}
	}

	// Strategy 2: Direct Edge Sources (Zen edge-4k9, Flixer edge-7h2, Raven edge-7d6)
	edges := []string{"edge-4k9", "edge-7h2", "edge-7d6"}
	for _, edge := range edges {
		if resp, err := e.extractEdgeSource(ctx, edge, mediaType, tmdbID, season, episode); err == nil && resp != nil {
			return resp, nil
		}
	}

	return nil, fmt.Errorf("failed to extract playable stream from gaiaflix for ID: %s", tmdbID)
}

func (e *GaiaFlixExtractor) extractMovieHLS(ctx context.Context, tmdbID string) (*models.ExtractResponse, error) {
	sourceAPI := fmt.Sprintf("https://gaiaflix.live/api/gaiaflix-movie-source?id=%s", tmdbID)
	headers := map[string]string{
		"User-Agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 Chrome/126.0.0.0 Safari/537.36",
		"Referer":    "https://gaiaflix.live/",
		"Origin":     "https://gaiaflix.live",
	}

	body, code, err := e.client.FastGet(ctx, sourceAPI, headers, 1024*1024)
	if err != nil || code != 200 {
		return nil, fmt.Errorf("failed to fetch gaiaflix-movie-source: %v (code %d)", err, code)
	}

	var data struct {
		Sources []struct {
			URL     string `json:"url"`
			Quality string `json:"quality"`
			Type    string `json:"type"`
		} `json:"sources"`
	}

	if err := json.Unmarshal(body, &data); err != nil || len(data.Sources) == 0 {
		return nil, fmt.Errorf("no sources in response")
	}

	rawPath := data.Sources[0].URL
	directStreamURL := fmt.Sprintf("https://gaiaflix.live%s", rawPath)

	// Decode embedded base64 token if pointing to rousav.tech master HLS
	if idx := strings.Index(rawPath, "id="); idx != -1 {
		token := rawPath[idx+3:]
		if ampIdx := strings.Index(token, "&"); ampIdx != -1 {
			token = token[:ampIdx]
		}
		if decoded, err := decodeBase64Safe(token); err == nil && (strings.HasPrefix(decoded, "http://") || strings.HasPrefix(decoded, "https://")) {
			directStreamURL = decoded
		}
	}

	return &models.ExtractResponse{
		Success:     true,
		OriginalURL: fmt.Sprintf("https://gaiaflix.live/movie/%s", tmdbID),
		PlayableURL: directStreamURL,
		Title:       fmt.Sprintf("GaiaFlix Movie %s", tmdbID),
		NeedsProxy:  true,
		Headers: map[string]string{
			"Referer":    "https://gaiaflix.live/",
			"User-Agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 Chrome/126.0.0.0 Safari/537.36",
		},
	}, nil
}

func (e *GaiaFlixExtractor) extractEdgeSource(ctx context.Context, edgeKey, mediaType, tmdbID, season, episode string) (*models.ExtractResponse, error) {
	edgeURL := fmt.Sprintf("https://gaiaflix.live/api/playback-source?source=%s&tmdb_id=%s&media_type=%s", edgeKey, tmdbID, mediaType)
	if mediaType == "tv" {
		edgeURL += fmt.Sprintf("&season=%s&episode=%s", season, episode)
	}

	headers := map[string]string{
		"User-Agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 Chrome/126.0.0.0 Safari/537.36",
		"Referer":    "https://gaiaflix.live/",
		"Origin":     "https://gaiaflix.live",
	}

	body, code, err := e.client.FastGet(ctx, edgeURL, headers, 1024*1024)
	if err != nil || code != 200 {
		return nil, fmt.Errorf("failed to fetch playback-source: %v (code %d)", err, code)
	}

	var data struct {
		Sources []struct {
			URL     string `json:"url"`
			Quality string `json:"quality"`
			Type    string `json:"type"`
		} `json:"sources"`
	}

	if err := json.Unmarshal(body, &data); err != nil || len(data.Sources) == 0 {
		return nil, fmt.Errorf("no sources in edge %s", edgeKey)
	}

	var bestURL string
	qualities := make(map[string]string)

	for _, s := range data.Sources {
		if s.URL == "" || s.Type == "embed" {
			continue
		}
		q := s.Quality
		if q == "" {
			q = "1080p"
		}
		fullURL := s.URL
		if !strings.HasPrefix(fullURL, "http") {
			fullURL = "https://gaiaflix.live" + fullURL
		}
		qualities[q] = fullURL

		if strings.Contains(strings.ToLower(q), "1080p") || bestURL == "" {
			bestURL = fullURL
		}
	}

	if bestURL == "" {
		return nil, fmt.Errorf("no valid video streams in edge %s", edgeKey)
	}

	title := fmt.Sprintf("GaiaFlix Stream %s", tmdbID)
	if mediaType == "tv" {
		title = fmt.Sprintf("GaiaFlix TV S%02sE%02s (%s)", season, episode, tmdbID)
	}

	return &models.ExtractResponse{
		Success:     true,
		OriginalURL: edgeURL,
		PlayableURL: bestURL,
		Title:       title,
		Qualities:   qualities,
		NeedsProxy:  true,
		Headers: map[string]string{
			"Referer":    "https://gaiaflix.live/",
			"User-Agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 Chrome/126.0.0.0 Safari/537.36",
		},
	}, nil
}

func decodeBase64Safe(input string) (string, error) {
	norm := strings.ReplaceAll(input, "-", "+")
	norm = strings.ReplaceAll(norm, "_", "/")
	for len(norm)%4 != 0 {
		norm += "="
	}
	bytes, err := base64.StdEncoding.DecodeString(norm)
	if err != nil {
		return "", err
	}
	return string(bytes), nil
}
