package main

import (
	"fmt"
	"log"
	"net/http"
	"time"
	"url-video-stream-server/internal/cache"
	"url-video-stream-server/internal/config"
	"url-video-stream-server/internal/extractor"
	"url-video-stream-server/internal/handler"
	"url-video-stream-server/internal/proxy"
	"url-video-stream-server/internal/realtime"
)

func main() {
	cfg := config.LoadConfig()

	// Initialize Adaptive Cache with Dynamic TTL & Singleflight Request Deduplication
	memCache := cache.NewMemoryCache(30 * time.Minute)

	// Initialize Extractor Router with Fast-Path & Parallel Multi-Strategy Racing
	router := extractor.NewRouter(cfg)

	// Initialize Handlers
	extractHandler := handler.NewExtractHandler(router, memCache)
	streamProxy := proxy.NewStreamProxy()

	// Initialize Telegram Reverse Proxy (Pyrogram Range Stream & Extractor)
	tgProxy := handler.NewTelegramProxy(cfg.TelegramBackendURL, cfg.TelegramSecret)

	// Initialize Realtime Hub (Encrypted Chat Relay, Offline Queue, WebRTC Calls & Party Mode)
	realtimeHub := realtime.NewHub()
	go realtimeHub.Run()
	connectHandler := handler.NewConnectHandler(realtimeHub)

	// Setup HTTP Mux
	mux := http.NewServeMux()

	// Dual-Engine Health Check for UptimeRobot
	healthHandler := handler.NewHealthHandler(tgProxy)
	mux.Handle("/health", healthHandler)

	// Root welcome endpoint
	mux.HandleFunc("/", func(w http.ResponseWriter, r *http.Request) {
		if r.URL.Path != "/" {
			http.NotFound(w, r)
			return
		}
		w.Header().Set("Content-Type", "application/json")
		tgOnline, _ := tgProxy.CheckHealth()
		fmt.Fprintf(w, `{"message":"Hyper-Speed Video Stream & Extraction Server ⚡","version":"4.0.0","go_engine":true,"telegram_streamer":%t}`, tgOnline)
	})

	// Unified Hyper-Speed Extraction Endpoint (/api/extract)
	mux.Handle("/api/extract", extractHandler)

	// Dedicated Universal Extractor Endpoint (/api/universal)
	mux.Handle("/api/universal", extractHandler)

	// Zero-Copy Video Stream Proxy Endpoint (/api/proxy)
	mux.Handle("/api/proxy", streamProxy)

	// PimpBunny Dedicated Extract + Same-Host Relay (/api/pimpbunny/extract, /api/pb-stream)
	// Required because PimpBunny's `v-acctoken` only works when the page fetch and
	// the media request originate from the same IP.
	pbHandler := handler.NewPimpBunnyHandler(router, streamProxy)
	mux.HandleFunc("/api/pimpbunny/extract", pbHandler.ServeExtract)
	mux.HandleFunc("/api/pb-stream", pbHandler.ServeRelay)

	// TikPorn Dedicated Feed, Models, Profile, Search, Trends & Image Proxy Endpoints
	tpHandler := handler.NewTikPornHandler(streamProxy)
	mux.HandleFunc("/api/tikporn/feed", tpHandler.ServeFeed)
	mux.HandleFunc("/api/tikporn/models", tpHandler.ServeModels)
	mux.HandleFunc("/api/tikporn/profile", tpHandler.ServeProfile)
	mux.HandleFunc("/api/tikporn/search", tpHandler.ServeSearch)
	mux.HandleFunc("/api/tikporn/trends", tpHandler.ServeTrends)
	mux.HandleFunc("/api/tikporn/image-proxy", tpHandler.ServeImageProxy)

	// Telegram Direct Streaming & Media Endpoints
	mux.Handle("/stream/", tgProxy)
	mux.Handle("/download/", tgProxy)
	mux.Handle("/thumb/", tgProxy)
	mux.Handle("/ping", tgProxy)
	mux.Handle("/extract", tgProxy)

	// Realtime WebSocket Endpoint
	mux.HandleFunc("/ws", func(w http.ResponseWriter, r *http.Request) {
		realtime.ServeWs(realtimeHub, w, r)
	})

	// Connect Code Endpoints (6-digit peer discovery)
	mux.HandleFunc("/api/connect/generate", connectHandler.GenerateCode)
	mux.HandleFunc("/api/connect/resolve", connectHandler.ResolveCode)

	// Watch Party Endpoints (Active Public Rooms & Room Resolution)
	partyHandler := handler.NewPartyHandler(realtimeHub)
	mux.HandleFunc("/api/party/active", partyHandler.GetActiveRooms)
	mux.HandleFunc("/api/party/rooms", partyHandler.GetActiveRooms)
	mux.HandleFunc("/api/party/resolve", partyHandler.ResolveRoom)

	// High-concurrency tuned HTTP server configuration
	addr := fmt.Sprintf(":%s", cfg.Port)
	server := &http.Server{
		Addr:              addr,
		Handler:           mux,
		ReadHeaderTimeout: 3 * time.Second,
		ReadTimeout:       15 * time.Second,
		WriteTimeout:      0, // Zero for unbounded video chunk streaming
		IdleTimeout:       120 * time.Second,
	}

	log.Printf("⚡ Hyper-Speed Video Stream & Extraction Server starting on %s ...", addr)
	if err := server.ListenAndServe(); err != nil && err != http.ErrServerClosed {
		log.Fatalf("Server failed to start: %v", err)
	}
}
