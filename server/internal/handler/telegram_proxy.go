package handler

import (
	"encoding/json"
	"log"
	"net/http"
	"net/http/httputil"
	"net/url"
	"strings"
	"time"
)

// TelegramProxy reverse-proxies Telegram media streaming, download, and thumb requests
// to the internal Python FastAPI/Pyrogram engine running on localhost.
type TelegramProxy struct {
	proxy     *httputil.ReverseProxy
	targetURL string
	secret    string
}

func NewTelegramProxy(targetURL string, secret string) *TelegramProxy {
	if targetURL == "" {
		targetURL = "http://127.0.0.1:8000"
	}
	targetURL = strings.TrimRight(targetURL, "/")
	target, err := url.Parse(targetURL)
	if err != nil {
		log.Fatalf("Invalid Telegram backend URL %s: %v", targetURL, err)
	}

	proxy := httputil.NewSingleHostReverseProxy(target)
	origDirector := proxy.Director
	trimmedSecret := strings.TrimSpace(secret)
	proxy.Director = func(req *http.Request) {
		origDirector(req)
		if trimmedSecret != "" {
			req.Header.Set("X-TG-Streamer-Secret", trimmedSecret)
			req.Header.Set("Authorization", "Bearer "+trimmedSecret)
		}
	}

	// Flush immediately for streaming video chunks to player
	proxy.FlushInterval = -1

	// Custom error handler for friendly diagnostic output
	proxy.ErrorHandler = func(w http.ResponseWriter, r *http.Request, err error) {
		log.Printf("⚠️ Telegram proxy error for %s: %v", r.URL.Path, err)
		w.Header().Set("Content-Type", "application/json")
		w.Header().Set("Access-Control-Allow-Origin", "*")
		w.WriteHeader(http.StatusServiceUnavailable)
		_ = json.NewEncoder(w).Encode(map[string]interface{}{
			"success": false,
			"error":   "Telegram Streaming Engine is starting up or temporarily unavailable",
			"detail":  err.Error(),
			"hint":    "Check if API_ID, API_HASH, and BOT_TOKEN are configured in environment variables",
		})
	}

	return &TelegramProxy{
		proxy:     proxy,
		targetURL: targetURL,
		secret:    trimmedSecret,
	}
}

func (tp *TelegramProxy) ServeHTTP(w http.ResponseWriter, r *http.Request) {
	// Enable CORS for web apps & players
	w.Header().Set("Access-Control-Allow-Origin", "*")
	w.Header().Set("Access-Control-Allow-Methods", "GET, HEAD, POST, OPTIONS")
	w.Header().Set("Access-Control-Allow-Headers", "*")
	w.Header().Set("Access-Control-Expose-Headers", "Content-Length, Content-Range, Accept-Ranges, Content-Type")

	if r.Method == "OPTIONS" {
		w.WriteHeader(http.StatusOK)
		return
	}

	tp.proxy.ServeHTTP(w, r)
}

// CheckHealth queries the internal Python engine's /ping endpoint
func (tp *TelegramProxy) CheckHealth() (bool, map[string]interface{}) {
	client := &http.Client{Timeout: 2 * time.Second}
	req, err := http.NewRequest("GET", tp.targetURL+"/ping", nil)
	if err != nil {
		return false, map[string]interface{}{"status": "offline", "error": err.Error()}
	}
	if tp.secret != "" {
		req.Header.Set("X-TG-Streamer-Secret", tp.secret)
		req.Header.Set("Authorization", "Bearer "+tp.secret)
	}
	resp, err := client.Do(req)
	if err != nil {
		return false, map[string]interface{}{
			"status": "offline",
			"error":  err.Error(),
		}
	}
	defer resp.Body.Close()

	var data map[string]interface{}
	if err := json.NewDecoder(resp.Body).Decode(&data); err != nil {
		return resp.StatusCode == http.StatusOK, map[string]interface{}{
			"status": "online",
		}
	}

	return resp.StatusCode == http.StatusOK, data
}
