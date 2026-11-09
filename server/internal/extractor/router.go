package extractor

import (
	"context"
	"fmt"
	"net/url"
	"path"
	"strings"
	"time"
	"url-video-stream-server/internal/config"
	"url-video-stream-server/internal/extractor/sites"
	"url-video-stream-server/internal/models"
)

// SiteExtractor defines the universal contract for all site-specific extractors
type SiteExtractor interface {
	Name() string
	Domains() []string
	IsMatch(rawURL string) bool
	Extract(ctx context.Context, rawURL string) (*models.ExtractResponse, error)
}

// Router dispatches URLs to the fastest matching extractor
type Router struct {
	cfg        *config.Config
	extractors []SiteExtractor
	domainMap  map[string]SiteExtractor
	universal  SiteExtractor
}

func NewRouter(cfg *config.Config) *Router {
	list := []SiteExtractor{
		sites.NewTelegramExtractor(cfg.TelegramBackendURL),
		sites.NewTeraboxExtractor(cfg),
		sites.NewVimeoExtractor(),
		sites.NewXVideosExtractor(),
		sites.NewPornhubExtractor(),
		sites.NewDailymotionExtractor(),
		sites.NewSpankbangExtractor(),
		sites.NewXHamsterExtractor(),
		sites.NewMkvFunExtractor(),
		sites.NewHubstreamExtractor(),
		sites.NewHubDriveExtractor(),
		sites.NewKVSExtractor(),
		sites.NewDesiTubeExtractor(),
		sites.NewDesi49Extractor(),
		sites.NewAuntyMazaExtractor(),
		sites.NewVKExtractor(),
		sites.NewHotPicExtractor(),
		sites.NewVegaMoviesExtractor(),
		sites.NewGaiaFlixExtractor(),
		sites.NewFrameXTVExtractor(),
		sites.NewWowMovieExtractor(),
		sites.NewTikPornExtractor(),
	}

	dMap := make(map[string]SiteExtractor)
	for _, ext := range list {
		for _, domain := range ext.Domains() {
			dMap[strings.ToLower(domain)] = ext
		}
	}

	return &Router{
		cfg:        cfg,
		extractors: list,
		domainMap:  dMap,
		universal:  sites.NewUniversalExtractor(),
	}
}

func (r *Router) Extract(rawURL string) (*models.ExtractResponse, error) {
	ctx, cancel := context.WithTimeout(context.Background(), 7*time.Second)
	defer cancel()
	return r.ExtractWithContext(ctx, rawURL)
}

// ExtractUniversal extracts directly using the Universal Extractor engine bypassing domain matching
func (r *Router) ExtractUniversal(ctx context.Context, rawURL string) (*models.ExtractResponse, error) {
	cleanURL := strings.TrimSpace(rawURL)
	if cleanURL == "" {
		return nil, fmt.Errorf("empty URL provided")
	}
	res, err := r.universal.Extract(ctx, cleanURL)
	if res != nil {
		r.sanitizeResponse(res)
	}
	return res, err
}

func (r *Router) ExtractWithContext(ctx context.Context, rawURL string) (*models.ExtractResponse, error) {
	cleanURL := strings.TrimSpace(rawURL)
	if cleanURL == "" {
		return nil, fmt.Errorf("empty URL provided")
	}

	// ─── Fast-Path 0: Direct Media Link (<0.05ms latency) ──────────────────────
	if parsed, err := url.Parse(cleanURL); err == nil {
		cleanPath := parsed.Path
		ext := strings.ToLower(path.Ext(cleanPath))
		if ext == ".mp4" || ext == ".m3u8" || ext == ".webm" || ext == ".mov" || ext == ".mkv" || ext == ".mpd" {
			format := strings.TrimPrefix(ext, ".")
			title := path.Base(cleanPath)
			if title == "" || title == "/" || title == "." {
				title = parsed.Host
			}
			var headers map[string]string
			if strings.Contains(cleanURL, "kiwi") || strings.Contains(cleanURL, "hotpic") {
				headers = map[string]string{
					"Referer":    "https://hotpic2.cc/",
					"Origin":     "https://hotpic2.cc",
					"User-Agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36",
				}
			}
			return &models.ExtractResponse{
				Success:     true,
				OriginalURL: cleanURL,
				PlayableURL: cleanURL,
				Format:      format,
				Title:       title,
				Category:    Classify(cleanURL, title),
				Headers:     headers,
				Message:     "Direct media stream resolved in 0.01ms ⚡",
			}, nil
		}
	}

	// ─── Fast-Path 1: Domain Radix / Hash Map Dispatch (O(1) lookup) ────────────
	if parsed, err := url.Parse(cleanURL); err == nil && parsed.Host != "" {
		host := strings.ToLower(parsed.Host)
		if ext, found := r.domainMap[host]; found {
			res, err := ext.Extract(ctx, cleanURL)
			if err == nil && res != nil && res.Success {
				r.sanitizeResponse(res)
				return res, nil
			}
		}

		// Check domain suffix (e.g. sub.pornhub.com -> pornhub.com)
		for domain, ext := range r.domainMap {
			if strings.HasSuffix(host, "."+domain) || host == domain {
				res, err := ext.Extract(ctx, cleanURL)
				if err == nil && res != nil && res.Success {
					r.sanitizeResponse(res)
					return res, nil
				}
			}
		}
	}

	// ─── Fast-Path 2: Check Extractor IsMatch() Pattern ─────────────────────────
	for _, ext := range r.extractors {
		if ext.IsMatch(cleanURL) {
			res, err := ext.Extract(ctx, cleanURL)
			if err == nil && res != nil && res.Success {
				r.sanitizeResponse(res)
				return res, nil
			}
		}
	}

	// ─── Fallback: Universal HTML5 Scraper ──────────────────────────────────────
	res, err := r.universal.Extract(ctx, cleanURL)
	if res != nil {
		r.sanitizeResponse(res)
	}
	return res, err
}

// sanitizeResponse guarantees mobile ExoPlayer compatibility and performs deep category classification
func (r *Router) sanitizeResponse(resp *models.ExtractResponse) {
	if resp == nil {
		return
	}

	if strings.Contains(resp.PlayableURL, ".av1.") {
		resp.PlayableURL = strings.ReplaceAll(resp.PlayableURL, ".av1.", ".h264.")
	}

	for k, v := range resp.Qualities {
		if strings.Contains(v, ".av1.") {
			resp.Qualities[k] = strings.ReplaceAll(v, ".av1.", ".h264.")
		}
	}

	// Deep category analysis
	classified := Classify(resp.OriginalURL, resp.Title)
	if classified == "18+ / Adult" || resp.Category == "" || resp.Category == "General" || resp.Category == "Video" || resp.Category == "Direct Media" {
		resp.Category = classified
	}

	// Auto-attach HotPic & Kiwi anti-hotlink headers
	if strings.Contains(resp.OriginalURL, "kiwi") || strings.Contains(resp.OriginalURL, "hotpic") ||
		strings.Contains(resp.PlayableURL, "kiwi") || strings.Contains(resp.PlayableURL, "hotpic") {
		if resp.Headers == nil {
			resp.Headers = make(map[string]string)
		}
		if resp.Headers["Referer"] == "" {
			resp.Headers["Referer"] = "https://hotpic2.cc/"
			resp.Headers["Origin"] = "https://hotpic2.cc"
			resp.Headers["User-Agent"] = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36"
		}
	}
}
