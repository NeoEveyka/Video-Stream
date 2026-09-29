package handler

import (
	"encoding/json"
	"net/http"
	"time"
)

type HealthHandler struct {
	tgProxy *TelegramProxy
}

func NewHealthHandler(tgProxy *TelegramProxy) *HealthHandler {
	return &HealthHandler{tgProxy: tgProxy}
}

func (h *HealthHandler) ServeHTTP(w http.ResponseWriter, r *http.Request) {
	w.Header().Set("Content-Type", "application/json")
	w.Header().Set("Access-Control-Allow-Origin", "*")

	tgOnline := false
	var tgDetails map[string]interface{}
	if h.tgProxy != nil {
		tgOnline, tgDetails = h.tgProxy.CheckHealth()
	}

	overallStatus := "ok"
	if !tgOnline {
		overallStatus = "degraded"
	}

	_ = json.NewEncoder(w).Encode(map[string]interface{}{
		"status":          overallStatus,
		"service":         "Unified Video Streaming & Extraction Engine 🚀",
		"go_engine":       "online",
		"telegram_engine": map[string]interface{}{
			"online":  tgOnline,
			"details": tgDetails,
		},
		"time": time.Now().UTC().Format(time.RFC3339),
	})
}
