package handler

import (
	"context"
	"encoding/base64"
	"encoding/json"
	"fmt"
	"io"
	"log"
	"net/http"
	"net/url"
	"strings"
	"sync"
	"time"

	"url-video-stream-server/internal/extractor"
	"url-video-stream-server/internal/httpx"
	"url-video-stream-server/internal/models"
	"url-video-stream-server/internal/proxy"
)

const (
	pbUserAgent = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36"

	// pbResolveTTL is how long a resolved direct stream is trusted without
	// re-validating it against the CDN.
	pbResolveTTL = 5 * time.Minute

	// pbVerifyWindow is the grace period during which a freshly resolved
	// stream is served without an extra validation probe.
	pbVerifyWindow = 45 * time.Second

	// pbExtractBudget is the total time allowed for one cold extraction.
	// PimpBunny's origin regularly needs 10-40s to render a watch page, so the
	// previous 15s budget turned normal-but-slow responses into hard failures
	// and the player never received a playable URL.
	pbExtractBudget = 45 * time.Second

	// pbExtractCacheTTL keeps a successful watch-page extraction warm. This is
	// what makes the player's automatic retry, quality switches and playlist
	// auto-next instant instead of paying another 10-40s origin fetch.
	pbExtractCacheTTL = 4 * time.Minute
)

// pbExtractEntry caches one successful router extraction for a watch page.
type pbExtractEntry struct {
	resp *models.ExtractResponse
	at   time.Time
}

// pbExtractCall deduplicates concurrent extractions of the same watch page so
// that a player retry arriving while the first request is still in flight does
// not launch a second (equally slow) origin fetch.
type pbExtractCall struct {
	done chan struct{}
	resp *models.ExtractResponse
	err  error
}

// pbRelayState caches the last resolved direct stream for one (page, quality).
type pbRelayState struct {
	direct     string
	verifiedAt time.Time
}

// pbRelayPayload is the base64url-encoded body of the relay `u` parameter.
type pbRelayPayload struct {
	Page    string `json:"p"`
	Quality string `json:"q,omitempty"`
}

// PimpBunnyHandler exposes a dedicated extract + relay pair for PimpBunny.
//
// Why a relay is required: PimpBunny (KVS engine) mints a `v-acctoken` that is
// bound to the IP which fetched the watch page. A token minted by Cloudflare or
// Render is rejected (HTTP 403) when a device requests the file, and a
// device-minted token is rejected when the server requests it. The only
// combination that works is "the same host fetches the page AND streams the
// bytes", which is exactly what this handler does.
//
// `playable_url` is still returned so clients on unblocked networks can stream
// directly and avoid relay bandwidth entirely.
type PimpBunnyHandler struct {
	router *extractor.Router
	relay  *proxy.StreamProxy

	mu    sync.Mutex
	cache map[string]pbRelayState

	emu      sync.Mutex
	extracts map[string]pbExtractEntry
	inflight map[string]*pbExtractCall
}

func NewPimpBunnyHandler(router *extractor.Router, relay *proxy.StreamProxy) *PimpBunnyHandler {
	return &PimpBunnyHandler{
		router:   router,
		relay:    relay,
		cache:    make(map[string]pbRelayState),
		extracts: make(map[string]pbExtractEntry),
		inflight: make(map[string]*pbExtractCall),
	}
}

// ── /api/pimpbunny/extract ───────────────────────────────────────────────────

// ServeExtract resolves a PimpBunny watch page and returns both the direct CDN
// URL and a device-safe relay URL for every available quality.
func (h *PimpBunnyHandler) ServeExtract(w http.ResponseWriter, r *http.Request) {
	w.Header().Set("Content-Type", "application/json")
	w.Header().Set("Access-Control-Allow-Origin", "*")
	w.Header().Set("Access-Control-Allow-Methods", "GET, POST, OPTIONS")
	w.Header().Set("Access-Control-Allow-Headers", "*")

	if r.Method == http.MethodOptions {
		w.WriteHeader(http.StatusOK)
		return
	}

	page := strings.TrimSpace(r.URL.Query().Get("url"))
	if page == "" && r.Method == http.MethodPost {
		var req models.ExtractRequest
		if err := json.NewDecoder(r.Body).Decode(&req); err == nil {
			page = strings.TrimSpace(req.URL)
		}
	}
	if page == "" {
		w.WriteHeader(http.StatusBadRequest)
		_ = json.NewEncoder(w).Encode(map[string]any{
			"success": false,
			"error":   "Missing url parameter",
		})
		return
	}
	if !strings.Contains(strings.ToLower(page), "pimpbunny") {
		w.WriteHeader(http.StatusBadRequest)
		_ = json.NewEncoder(w).Encode(map[string]any{
			"success": false,
			"error":   "This endpoint only accepts PimpBunny URLs",
		})
		return
	}

	start := time.Now()
	ctx, cancel := context.WithTimeout(r.Context(), pbExtractBudget)
	defer cancel()

	force := strings.EqualFold(r.URL.Query().Get("refresh"), "true")
	resp, err := h.extractPage(ctx, page, force)
	if err != nil || resp == nil || !resp.Success || resp.PlayableURL == "" {
		msg := "PimpBunny extraction failed"
		if err != nil {
			msg = err.Error()
		} else if resp != nil && resp.Message != "" {
			msg = resp.Message
		}
		log.Printf("❌ [PimpBunny] extract failed for %s: %s", page, msg)
		w.WriteHeader(http.StatusUnprocessableEntity)
		_ = json.NewEncoder(w).Encode(map[string]any{
			"success":      false,
			"original_url": page,
			"error":        msg,
		})
		return
	}

	scheme, host := requestBase(r)
	bestQuality := pickPBBestQualityLabel(resp)
	direct := pickPBStream(resp, bestQuality)

	relayQualities := make(map[string]string, len(resp.Qualities))
	for label := range resp.Qualities {
		relayQualities[label] = buildPBRelayURL(scheme, host, page, label)
	}
	if len(relayQualities) == 0 {
		relayQualities[bestQuality] = buildPBRelayURL(scheme, host, page, bestQuality)
	}

	h.remember(page, bestQuality, direct)

	log.Printf("🚀 [PimpBunny] %s -> %s (%d qualities) in %dms",
		page, bestQuality, len(relayQualities), time.Since(start).Milliseconds())

	_ = json.NewEncoder(w).Encode(map[string]any{
		"success":         true,
		"original_url":    page,
		"playable_url":    direct,
		"relay_url":       buildPBRelayURL(scheme, host, page, bestQuality),
		"quality":         bestQuality,
		"qualities":       resp.Qualities,
		"relay_qualities": relayQualities,
		"format":          resp.Format,
		"title":           resp.Title,
		"thumbnail_url":   resp.ThumbnailURL,
		"category":        resp.Category,
		"duration":        resp.Duration,
		"headers":         resp.Headers,
		"message":         "PimpBunny stream resolved (direct + relay) 🚀",
	})
}

// ── /api/pb-stream ───────────────────────────────────────────────────────────

// ServeRelay streams a PimpBunny file through this server. Because the page is
// fetched and the bytes are requested from the same host, the IP-bound
// `v-acctoken` stays valid and no device-side token is ever needed.
func (h *PimpBunnyHandler) ServeRelay(w http.ResponseWriter, r *http.Request) {
	payload, err := decodePBRelayPayload(r.URL.Query().Get("u"))
	if err != nil {
		http.Error(w, "Invalid relay payload", http.StatusBadRequest)
		return
	}

	force := r.URL.Query().Get("refresh") == "true"
	direct, err := h.ensureDirect(r.Context(), payload.Page, payload.Quality, force)
	if err != nil {
		http.Error(w, "Relay resolve failed: "+err.Error(), http.StatusBadGateway)
		return
	}

	// Re-dispatch through the shared stream proxy so Range seeking, HLS
	// rewriting and header handling behave exactly like every other stream.
	// Range responses must never be cached by an intermediary: a cached
	// `bytes=0-1023` slice would corrupt every later seek.
	w.Header().Set("Cache-Control", "no-store")

	q := r.URL.Query()
	q.Set("url", direct)
	q.Set("referer", pbSiteReferer(direct))
	q.Del("u")
	q.Del("refresh")

	relayReq := r.Clone(r.Context())
	relayReq.URL.RawQuery = q.Encode()
	h.relay.ServeHTTP(w, relayReq)
}

// ensureDirect returns a direct stream URL that is currently accepted by the
// CDN, re-extracting the page when the cached token has gone stale.
func (h *PimpBunnyHandler) ensureDirect(ctx context.Context, page, quality string, force bool) (string, error) {
	key := strings.ToLower(page) + "|" + strings.ToLower(quality)

	h.mu.Lock()
	state, cached := h.cache[key]
	h.mu.Unlock()

	if !force && cached && state.direct != "" {
		age := time.Since(state.verifiedAt)
		if age < pbVerifyWindow {
			return state.direct, nil
		}
		if age < pbResolveTTL && h.probe(ctx, state.direct) {
			h.remember(page, quality, state.direct)
			return state.direct, nil
		}
	}

	direct, err := h.extractDirect(ctx, page, quality)
	if err != nil {
		// Hand back the last known URL rather than failing the whole stream;
		// the proxy will surface a meaningful upstream status if it is dead.
		if cached && state.direct != "" {
			log.Printf("⚠️ [PimpBunny] re-extract failed (%v), reusing cached URL", err)
			return state.direct, nil
		}
		return "", err
	}

	h.remember(page, quality, direct)
	return direct, nil
}

func (h *PimpBunnyHandler) extractDirect(ctx context.Context, page, quality string) (string, error) {
	ctx, cancel := context.WithTimeout(ctx, pbExtractBudget)
	defer cancel()

	resp, err := h.extractPage(ctx, page, false)
	if err != nil {
		return "", err
	}
	if resp == nil || !resp.Success {
		return "", fmt.Errorf("extraction returned no stream")
	}

	direct := pickPBStream(resp, quality)
	if direct == "" {
		return "", fmt.Errorf("no playable stream found")
	}
	return direct, nil
}

// extractPage returns a successfully extracted watch page, using a short-lived
// cache and de-duplicating concurrent requests for the same page.
func (h *PimpBunnyHandler) extractPage(ctx context.Context, page string, force bool) (*models.ExtractResponse, error) {
	key := strings.ToLower(strings.TrimSpace(page))

	h.emu.Lock()
	if !force {
		if entry, ok := h.extracts[key]; ok && entry.resp != nil && time.Since(entry.at) < pbExtractCacheTTL {
			resp := entry.resp
			h.emu.Unlock()
			return resp, nil
		}
	}
	if call, ok := h.inflight[key]; ok {
		h.emu.Unlock()
		select {
		case <-call.done:
			return call.resp, call.err
		case <-ctx.Done():
			return nil, ctx.Err()
		}
	}
	call := &pbExtractCall{done: make(chan struct{})}
	h.inflight[key] = call
	h.emu.Unlock()

	resp, err := h.router.ExtractWithContext(ctx, page)

	h.emu.Lock()
	if err == nil && resp != nil && resp.Success && resp.PlayableURL != "" {
		h.extracts[key] = pbExtractEntry{resp: resp, at: time.Now()}
		if len(h.extracts) > 256 {
			for k, entry := range h.extracts {
				if time.Since(entry.at) >= pbExtractCacheTTL {
					delete(h.extracts, k)
				}
			}
		}
	}
	delete(h.inflight, key)
	h.emu.Unlock()

	call.resp, call.err = resp, err
	close(call.done)
	return resp, err
}

func (h *PimpBunnyHandler) remember(page, quality, direct string) {
	if direct == "" {
		return
	}
	key := strings.ToLower(page) + "|" + strings.ToLower(quality)
	h.mu.Lock()
	if len(h.cache) >= 512 {
		for k, entry := range h.cache {
			if time.Since(entry.verifiedAt) >= pbResolveTTL {
				delete(h.cache, k)
			}
		}
	}
	h.cache[key] = pbRelayState{direct: direct, verifiedAt: time.Now()}
	h.mu.Unlock()
}

// probe performs a 1-byte ranged request to confirm the CDN still accepts the
// token before we commit to streaming it.
func (h *PimpBunnyHandler) probe(ctx context.Context, target string) bool {
	reqCtx, cancel := context.WithTimeout(ctx, 6*time.Second)
	defer cancel()

	req, err := http.NewRequestWithContext(reqCtx, http.MethodGet, target, nil)
	if err != nil {
		return false
	}
	req.Header.Set("User-Agent", pbUserAgent)
	req.Header.Set("Referer", pbSiteReferer(target))
	req.Header.Set("Range", "bytes=0-0")

	resp, err := httpx.StreamingClient.HTTPClient().Do(req)
	if err != nil {
		return false
	}
	defer resp.Body.Close()
	_, _ = io.CopyN(io.Discard, resp.Body, 1)

	return resp.StatusCode == http.StatusOK || resp.StatusCode == http.StatusPartialContent
}

// ── helpers ──────────────────────────────────────────────────────────────────

// pickPBStream returns the direct URL for the requested quality label,
// falling back to the extractor's own best pick.
func pickPBStream(resp *models.ExtractResponse, quality string) string {
	if resp == nil {
		return ""
	}
	q := strings.ToLower(strings.TrimSpace(quality))
	if q != "" && len(resp.Qualities) > 0 {
		for label, streamURL := range resp.Qualities {
			if streamURL == "" {
				continue
			}
			if strings.ToLower(strings.TrimSpace(label)) == q {
				return streamURL
			}
		}
		for label, streamURL := range resp.Qualities {
			if streamURL == "" {
				continue
			}
			l := strings.ToLower(strings.TrimSpace(label))
			if strings.HasPrefix(l, q) || strings.HasPrefix(q, l) {
				return streamURL
			}
		}
	}
	return resp.PlayableURL
}

// pickPBBestQualityLabel returns the label of the highest-resolution quality.
func pickPBBestQualityLabel(resp *models.ExtractResponse) string {
	if resp == nil || len(resp.Qualities) == 0 {
		return ""
	}
	bestLabel := ""
	bestScore := -1
	for label := range resp.Qualities {
		score := 0
		for _, field := range strings.FieldsFunc(label, func(r rune) bool {
			return r < '0' || r > '9'
		}) {
			if len(field) < 3 || len(field) > 4 {
				continue
			}
			v := 0
			for _, ch := range field {
				v = v*10 + int(ch-'0')
			}
			if v > score && v <= 4320 {
				score = v
			}
		}
		if score > bestScore {
			bestScore = score
			bestLabel = label
		}
	}
	return bestLabel
}

// pbSiteReferer returns the site root referer the CDN accepts. The watch page
// URL itself is rejected with HTTP 403 by PimpBunny's CDN.
func pbSiteReferer(target string) string {
	u, err := url.Parse(target)
	if err != nil || u.Host == "" {
		return "https://pimpbunny.com/"
	}
	return fmt.Sprintf("%s://%s/", u.Scheme, u.Host)
}

func buildPBRelayURL(scheme, host, page, quality string) string {
	raw, err := json.Marshal(pbRelayPayload{Page: page, Quality: quality})
	if err != nil {
		return ""
	}
	encoded := base64.RawURLEncoding.EncodeToString(raw)
	return fmt.Sprintf("%s://%s/api/pb-stream?u=%s", scheme, host, url.QueryEscape(encoded))
}

func decodePBRelayPayload(value string) (*pbRelayPayload, error) {
	value = strings.TrimSpace(value)
	if value == "" {
		return nil, fmt.Errorf("missing payload")
	}
	raw, err := base64.RawURLEncoding.DecodeString(value)
	if err != nil {
		return nil, err
	}
	var payload pbRelayPayload
	if err := json.Unmarshal(raw, &payload); err != nil {
		return nil, err
	}
	if strings.TrimSpace(payload.Page) == "" {
		return nil, fmt.Errorf("empty page url")
	}
	if !strings.Contains(strings.ToLower(payload.Page), "pimpbunny") {
		return nil, fmt.Errorf("unsupported page url")
	}
	return &payload, nil
}

// requestBase derives the externally visible scheme and host of this server.
func requestBase(r *http.Request) (string, string) {
	host := r.Host
	if host == "" {
		host = "localhost:8080"
	}

	scheme := strings.TrimSpace(r.Header.Get("X-Forwarded-Proto"))
	if scheme == "" {
		if strings.HasPrefix(host, "localhost") || strings.HasPrefix(host, "127.0.0.1") || strings.HasPrefix(host, "10.0.2.2") {
			scheme = "http"
		} else {
			scheme = "https"
		}
	}
	return scheme, host
}
