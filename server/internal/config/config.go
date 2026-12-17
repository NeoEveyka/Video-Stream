package config

import (
	"os"
)

// Cloudflare Worker — Single Source of Truth for backend
const CFWorkerHost = "https://cnevoz.surify.online"
const CFWorkerProxyBase = "https://cnevoz.surify.online/proxy?url="

type Config struct {
	Port               string
	TeraboxNDUS        string
	WorkerProxy        string
	AllowedOrigin      string
	TelegramBackendURL string
	TelegramSecret     string
}

func LoadConfig() *Config {
	port := os.Getenv("PORT")
	if port == "" {
		port = "8080"
	}

	allowedOrigin := os.Getenv("ALLOWED_ORIGIN")
	if allowedOrigin == "" {
		allowedOrigin = "*"
	}

	tgStreamerURL := os.Getenv("TG_STREAMER_URL")
	if tgStreamerURL == "" {
		tgStreamerURL = "http://127.0.0.1:8000"
	}

	return &Config{
		Port:               port,
		TeraboxNDUS:        os.Getenv("TERABOX_NDUS"),
		WorkerProxy:        os.Getenv("WORKER_PROXY"),
		AllowedOrigin:      allowedOrigin,
		TelegramBackendURL: tgStreamerURL,
		TelegramSecret:     os.Getenv("TG_STREAMER_SECRET"),
	}
}
