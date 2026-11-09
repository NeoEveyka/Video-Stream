package proxy

import (
	"bytes"
	"fmt"
	"io"
	"log"
	"net"
	"net/http"
	"net/url"
	"regexp"
	"strconv"
	"strings"
	"url-video-stream-server/internal/adblock"
	"url-video-stream-server/internal/config"
	"url-video-stream-server/internal/httpx"
)

var (
	// Precompiled regular expressions for high-throughput HLS manifest rewriting
	uriAttrRegex = regexp.MustCompile(`URI=["']([^"']+)["']`)
)

type StreamProxy struct {
	client *httpx.Client
}

func NewStreamProxy() *StreamProxy {
	return &StreamProxy{
		client: httpx.StreamingClient,
	}
}

func isBlockedTargetURL(target string) bool {
	parsed, err := url.Parse(target)
	if err != nil {
		return true
	}
	if parsed.Scheme != "http" && parsed.Scheme != "https" {
		return true
	}
	host := strings.ToLower(parsed.Hostname())
	if host == "localhost" || host == "127.0.0.1" || host == "0.0.0.0" || host == "::1" || host == "169.254.169.254" || strings.HasSuffix(host, ".local") || strings.HasSuffix(host, ".internal") {
		return true
	}
	ip := net.ParseIP(host)
	if ip != nil {
		if ip.IsLoopback() || ip.IsPrivate() || ip.IsLinkLocalUnicast() || ip.IsLinkLocalMulticast() || ip.IsUnspecified() {
			return true
		}
	}
	return false
}

func (p *StreamProxy) ServeHTTP(w http.ResponseWriter, r *http.Request) {
	// CORS Headers for all client environments (Mobile, Web, Desktop, Smart TVs)
	w.Header().Set("Access-Control-Allow-Origin", "*")
	w.Header().Set("Access-Control-Allow-Methods", "GET, HEAD, OPTIONS")
	w.Header().Set("Access-Control-Allow-Headers", "*")
	w.Header().Set("Access-Control-Expose-Headers", "Content-Range, Content-Length, Accept-Ranges, Content-Type, X-Proxy-Cache")

	if r.Method == "OPTIONS" {
		w.WriteHeader(http.StatusOK)
		return
	}

	targetURL := r.URL.Query().Get("url")
	if targetURL == "" {
		http.Error(w, "Missing url parameter", http.StatusBadRequest)
		return
	}

	// Recursively unwrap nested proxy URLs
	for strings.Contains(targetURL, "/api/proxy?url=") {
		parsedProxy, err := url.Parse(targetURL)
		if err != nil {
			break
		}
		inner := parsedProxy.Query().Get("url")
		if inner == "" || inner == targetURL {
			break
		}
		targetURL = inner
	}

	// 🛑 SSRF Protection: Block access to local/private network and metadata IPs
	if isBlockedTargetURL(targetURL) {
		http.Error(w, "Forbidden: Target URL points to blocked internal or private IP address space", http.StatusForbidden)
		return
	}

	// 🛑 AdBlocker: Drop ad tracking and commercial requests instantly
	if adblock.IsAdURL(targetURL) {
		log.Printf("🛡️ [AdBlock] Suppressed ad network request: %s", targetURL)
		w.WriteHeader(http.StatusNoContent)
		return
	}

	method := r.Method
	if method != "GET" && method != "HEAD" {
		method = "GET"
	}

	upstreamReq, err := http.NewRequestWithContext(r.Context(), method, targetURL, nil)
	if err != nil {
		http.Error(w, "Invalid target URL: "+err.Error(), http.StatusBadRequest)
		return
	}

	// Forward critical mobile & desktop streaming headers
	upstreamReq.Header.Set("User-Agent", "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36")
	if rangeHeader := r.Header.Get("Range"); rangeHeader != "" {
		upstreamReq.Header.Set("Range", rangeHeader)
	}

	// 1. Forward client-supplied custom Referer or Origin if present
	if customRef := r.URL.Query().Get("referer"); customRef != "" {
		upstreamReq.Header.Set("Referer", customRef)
	} else if clientRef := r.Header.Get("X-Referer"); clientRef != "" {
		upstreamReq.Header.Set("Referer", clientRef)
	}
	if customOrigin := r.URL.Query().Get("origin"); customOrigin != "" {
		upstreamReq.Header.Set("Origin", customOrigin)
	}

	// 2. Auto Referer & Origin spoofing based on target domain
	lowerTarget := strings.ToLower(targetURL)
	if upstreamReq.Header.Get("Referer") == "" {
		if strings.Contains(lowerTarget, "phncdn") || strings.Contains(lowerTarget, "pornhub") {
			upstreamReq.Header.Set("Referer", "https://www.pornhub.com/")
		} else if strings.Contains(lowerTarget, "xvideos") || strings.Contains(lowerTarget, "xnxx") {
			upstreamReq.Header.Set("Referer", "https://www.xvideos.com/")
		} else if strings.Contains(lowerTarget, "ok.ru") || strings.Contains(lowerTarget, "okcdn.ru") {
			upstreamReq.Header.Set("Referer", "https://ok.ru/")
		} else if strings.Contains(lowerTarget, "vk.com") || strings.Contains(lowerTarget, "vkvideo.ru") || strings.Contains(lowerTarget, "userapi.com") {
			upstreamReq.Header.Set("Referer", "https://vk.com/")
		} else if strings.Contains(lowerTarget, "xhamster") || strings.Contains(lowerTarget, "xhcdn") || strings.Contains(lowerTarget, "xhpingcdn") {
			upstreamReq.Header.Set("Referer", "https://xhamster.com/")
		} else if strings.Contains(lowerTarget, "hubstream") || strings.Contains(lowerTarget, "luminaryvision") || strings.Contains(lowerTarget, "riverstonecreativehub") {
			upstreamReq.Header.Set("Referer", "https://hubstream.art/")
			upstreamReq.Header.Set("Origin", "https://hubstream.art")
		} else if strings.Contains(lowerTarget, "youx") || strings.Contains(lowerTarget, "txxx") || strings.Contains(lowerTarget, "hotmovs") {
			upstreamReq.Header.Set("Referer", "https://www.youx.xxx/")
		} else if strings.Contains(lowerTarget, "kiwi") || strings.Contains(lowerTarget, "hotpic") {
			upstreamReq.Header.Set("Referer", "https://hotpic2.cc/")
			upstreamReq.Header.Set("Origin", "https://hotpic2.cc")
		} else if strings.Contains(lowerTarget, "pvtcdn") || strings.Contains(lowerTarget, "desi49") {
			upstreamReq.Header.Set("Referer", "https://www.desi49.nl/")
			upstreamReq.Header.Set("Origin", "https://www.desi49.nl")
		} else if strings.Contains(lowerTarget, "auntymaza") {
			upstreamReq.Header.Set("Referer", "https://auntymaza.co.im/")
			upstreamReq.Header.Set("Origin", "https://auntymaza.co.im")
		} else if strings.Contains(lowerTarget, "luluvido") || strings.Contains(lowerTarget, "luluvdo") || strings.Contains(lowerTarget, "lulustream") || strings.Contains(lowerTarget, "tnmr.org") {
			upstreamReq.Header.Set("Referer", "https://luluvido.com/")
			upstreamReq.Header.Set("Origin", "https://luluvido.com")
		} else if strings.Contains(lowerTarget, "tik.porn") || strings.Contains(lowerTarget, "image-cdn") || strings.Contains(lowerTarget, "video-cdn") {
			upstreamReq.Header.Set("Referer", "https://tik.porn/")
			upstreamReq.Header.Set("Origin", "https://tik.porn")
		}
	}

	// phncdn / pornhub / pvtcdn / tnmr / tik.porn streams block datacenter IPs. Route them directly through Cloudflare Edge Worker
	if strings.Contains(lowerTarget, "phncdn") || strings.Contains(lowerTarget, "pornhub") || strings.Contains(lowerTarget, "pvtcdn") || strings.Contains(lowerTarget, "desi49") || strings.Contains(lowerTarget, "tnmr.org") || strings.Contains(lowerTarget, "luluvido") || strings.Contains(lowerTarget, "luluvdo") || strings.Contains(lowerTarget, "lulustream") || strings.Contains(lowerTarget, "tik.porn") || strings.Contains(lowerTarget, "image-cdn.tik.porn") || strings.Contains(lowerTarget, "video-cdn.tik.porn") {
		workerURL := fmt.Sprintf("%s%s", config.CFWorkerProxyBase, url.QueryEscape(targetURL))
		if ref := upstreamReq.Header.Get("Referer"); ref != "" {
			workerURL += "&referer=" + url.QueryEscape(ref)
		} else if strings.Contains(lowerTarget, "tik.porn") || strings.Contains(lowerTarget, "image-cdn") || strings.Contains(lowerTarget, "video-cdn") {
			workerURL += "&referer=" + url.QueryEscape("https://tik.porn/")
		}
		if cfReq, cfErr := http.NewRequestWithContext(r.Context(), method, workerURL, r.Body); cfErr == nil {
			cfReq.Header = upstreamReq.Header.Clone()
			cfReq.Header.Set("User-Agent", "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/130.0.0.0 Safari/537.36")
			upstreamReq = cfReq
		}
	}

	upstreamResp, err := p.client.HTTPClient().Do(upstreamReq)
	// Fallback: if direct connection failed or returned error status (e.g. 403, 404, 410, 5xx), try CF Worker.
	// PimpBunny is excluded: its `v-acctoken` is only valid for the IP that fetched the
	// page, so a Cloudflare-egress retry can never succeed (always 403) and only adds latency.
	isPimpBunnyTarget := strings.Contains(lowerTarget, "pimpbunny")
	if (err != nil || (upstreamResp != nil && upstreamResp.StatusCode >= 400)) && !strings.Contains(targetURL, "workers.dev") && !isPimpBunnyTarget {
		if upstreamResp != nil {
			upstreamResp.Body.Close()
		}
		ref := upstreamReq.Header.Get("Referer")
		workerURL := fmt.Sprintf("%s%s", config.CFWorkerProxyBase, url.QueryEscape(targetURL))
		if ref != "" {
			workerURL += "&referer=" + url.QueryEscape(ref)
		}
		if fallbackReq, fErr := http.NewRequestWithContext(r.Context(), method, workerURL, r.Body); fErr == nil {
			fallbackReq.Header = upstreamReq.Header.Clone()
			upstreamResp, err = p.client.HTTPClient().Do(fallbackReq)
		}
	}

	if err != nil {
		http.Error(w, "Proxy error: "+err.Error(), http.StatusBadGateway)
		return
	}
	defer upstreamResp.Body.Close()

	ct := upstreamResp.Header.Get("Content-Type")
	lowerCD := strings.ToLower(upstreamResp.Header.Get("Content-Disposition"))

	// Ensure accurate Video MIME types so mobile players (ExoPlayer/AVPlayer) enable full seeking
	if strings.Contains(lowerTarget, ".mkv") || strings.Contains(lowerCD, ".mkv") || strings.Contains(lowerTarget, "matroska") {
		w.Header().Set("Content-Type", "video/x-matroska")
	} else if strings.Contains(lowerTarget, ".mp4") || strings.Contains(lowerCD, ".mp4") {
		w.Header().Set("Content-Type", "video/mp4")
	} else if strings.Contains(lowerTarget, ".webm") || strings.Contains(lowerCD, ".webm") {
		w.Header().Set("Content-Type", "video/webm")
	} else if ct != "" {
		w.Header().Set("Content-Type", ct)
	}

	// Remove attachment disposition to prevent players from treating it as a non-seekable download
	w.Header().Del("Content-Disposition")

	isHlsManifest := strings.Contains(strings.ToLower(ct), "mpegurl") ||
		strings.HasSuffix(strings.ToLower(r.URL.Path), ".m3u8") ||
		strings.Contains(strings.ToLower(targetURL), ".m3u8")

	if cr := upstreamResp.Header.Get("Content-Range"); cr != "" {
		w.Header().Set("Content-Range", cr)
	}
	if ar := upstreamResp.Header.Get("Accept-Ranges"); ar != "" {
		w.Header().Set("Accept-Ranges", ar)
	} else {
		w.Header().Set("Accept-Ranges", "bytes")
	}

	// Determine public proxy prefix for rewriting manifest entries
	scheme := "http"
	if r.TLS != nil || r.Header.Get("X-Forwarded-Proto") == "https" {
		scheme = "https"
	}
	host := r.Host
	if host == "" {
		host = "localhost:8080"
	}
	proxyPrefix := fmt.Sprintf("%s://%s/api/proxy?url=", scheme, host)

	// Filter HLS manifest to strip ad tags and rewrite relative/child URLs to stream through proxy
	if isHlsManifest && method == "GET" && upstreamResp.StatusCode == http.StatusOK {
		rawBody, readErr := io.ReadAll(upstreamResp.Body)
		if readErr == nil {
			refererParam := upstreamReq.Header.Get("Referer")
			filteredBody := adblock.FilterM3U8(string(rawBody))
			rewrittenBody := rewriteHlsManifest(filteredBody, targetURL, proxyPrefix, refererParam)
			bodyBytes := []byte(rewrittenBody)
			w.Header().Set("Content-Type", "application/vnd.apple.mpegurl")
			w.Header().Set("Content-Length", strconv.Itoa(len(bodyBytes)))
			w.WriteHeader(upstreamResp.StatusCode)
			_, _ = io.Copy(w, bytes.NewReader(bodyBytes))
			return
		}
	}

	w.Header().Set("X-Content-Type-Options", "nosniff")
	if upstreamResp.StatusCode == http.StatusOK || upstreamResp.StatusCode == http.StatusPartialContent {
		if w.Header().Get("Cache-Control") == "" {
			w.Header().Set("Cache-Control", "public, max-age=86400, stale-while-revalidate=3600")
		}
	}

	if cl := upstreamResp.Header.Get("Content-Length"); cl != "" {
		w.Header().Set("Content-Length", cl)
	}

	w.WriteHeader(upstreamResp.StatusCode)

	// Flush headers immediately so client players (ExoPlayer / AVPlayer / MediaKit) start decoding before entire stream downloads
	var flusher http.Flusher
	if f, ok := w.(http.Flusher); ok {
		flusher = f
		flusher.Flush()
	}

	if method != "HEAD" {
		bufPtr := httpx.LargeBufferPool.Get().(*[]byte)
		defer httpx.LargeBufferPool.Put(bufPtr)

		// Low-latency initial burst: read first 32KB and flush immediately so player demuxer starts decoding instantly
		firstChunkSize := 32 * 1024
		firstBuf := (*bufPtr)[:firstChunkSize]
		n, readErr := io.ReadFull(upstreamResp.Body, firstBuf)
		if n > 0 {
			_, _ = w.Write(firstBuf[:n])
			if flusher != nil {
				flusher.Flush()
			}
		}
		if readErr == nil || readErr == io.ErrUnexpectedEOF {
			_, _ = io.CopyBuffer(w, upstreamResp.Body, *bufPtr)
		}
	}
}

// rewriteHlsManifest resolves relative paths in HLS playlists and routes sub-manifests and chunks through Go proxy
func rewriteHlsManifest(content string, targetURL string, proxyPrefix string, referer string) string {
	targetParsed, err := url.Parse(targetURL)
	if err != nil {
		return content
	}

	lines := strings.Split(content, "\n")
	var result []string

	for _, line := range lines {
		trimmed := strings.TrimSpace(line)

		// 1. Rewrite URI attributes in tags
		if strings.HasPrefix(trimmed, "#") {
			if uriAttrRegex.MatchString(line) {
				line = uriAttrRegex.ReplaceAllStringFunc(line, func(match string) string {
					sub := uriAttrRegex.FindStringSubmatch(match)
					if len(sub) > 1 {
						rawUri := sub[1]
						if strings.Contains(rawUri, "/api/proxy?url=") || strings.Contains(rawUri, "workers.dev") {
							return match
						}
						resolved, parseErr := targetParsed.Parse(rawUri)
						if parseErr == nil {
							if targetParsed.RawQuery != "" && resolved.RawQuery == "" {
								resolved.RawQuery = targetParsed.RawQuery
							}
							proxiedUrl := proxyPrefix + url.QueryEscape(resolved.String())
							if referer != "" {
								proxiedUrl += "&referer=" + url.QueryEscape(referer)
							}
							return fmt.Sprintf(`URI="%s"`, proxiedUrl)
						}
					}
					return match
				})
			}
			result = append(result, line)
			continue
		}

		// 2. Rewrite direct segment and sub-playlist URI lines
		if trimmed != "" && !strings.HasPrefix(trimmed, "#") {
			if !strings.Contains(trimmed, "/api/proxy?url=") && !strings.Contains(trimmed, "workers.dev") {
				resolved, parseErr := targetParsed.Parse(trimmed)
				if parseErr == nil {
					if targetParsed.RawQuery != "" && resolved.RawQuery == "" {
						resolved.RawQuery = targetParsed.RawQuery
					}
					proxiedUrl := proxyPrefix + url.QueryEscape(resolved.String())
					if referer != "" {
						proxiedUrl += "&referer=" + url.QueryEscape(referer)
					}
					line = proxiedUrl
				}
			}
			result = append(result, line)
			continue
		}

		result = append(result, line)
	}

	return strings.Join(result, "\n")
}
