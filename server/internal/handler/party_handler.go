package handler

import (
	"encoding/json"
	"net/http"
	"strings"
	"url-video-stream-server/internal/realtime"
)

type PartyHandler struct {
	hub *realtime.Hub
}

func NewPartyHandler(hub *realtime.Hub) *PartyHandler {
	return &PartyHandler{hub: hub}
}

// GetActiveRooms returns all active public watch parties
func (h *PartyHandler) GetActiveRooms(w http.ResponseWriter, r *http.Request) {
	w.Header().Set("Content-Type", "application/json")
	w.Header().Set("Access-Control-Allow-Origin", "*")
	w.Header().Set("Access-Control-Allow-Headers", "Content-Type")

	if r.Method == http.MethodOptions {
		w.WriteHeader(http.StatusOK)
		return
	}

	rooms := h.hub.GetActivePublicRooms()
	if rooms == nil {
		rooms = []*realtime.PartyRoomSummary{}
	}

	json.NewEncoder(w).Encode(map[string]interface{}{
		"success": true,
		"count":   len(rooms),
		"rooms":   rooms,
	})
}

// ResolveRoom resolves party room details by 6-digit code
func (h *PartyHandler) ResolveRoom(w http.ResponseWriter, r *http.Request) {
	w.Header().Set("Content-Type", "application/json")
	w.Header().Set("Access-Control-Allow-Origin", "*")
	w.Header().Set("Access-Control-Allow-Headers", "Content-Type")

	if r.Method == http.MethodOptions {
		w.WriteHeader(http.StatusOK)
		return
	}

	code := strings.TrimSpace(r.URL.Query().Get("code"))
	if code == "" {
		http.Error(w, `{"error":"Party code is required"}`, http.StatusBadRequest)
		return
	}

	room, found := h.hub.ResolvePartyByCode(code)
	if !found {
		http.Error(w, `{"error":"Party room not found or has ended"}`, http.StatusNotFound)
		return
	}

	json.NewEncoder(w).Encode(map[string]interface{}{
		"success": true,
		"room":    room,
	})
}
