package handler

import (
	"encoding/json"
	"net/http"
	"url-video-stream-server/internal/realtime"
)

type ConnectHandler struct {
	hub *realtime.Hub
}

func NewConnectHandler(hub *realtime.Hub) *ConnectHandler {
	return &ConnectHandler{hub: hub}
}

type GenerateCodeRequest struct {
	UserID    string `json:"userId"`
	UserName  string `json:"userName"`
	UserPhoto string `json:"userPhoto"`
}

type GenerateCodeResponse struct {
	Code      string `json:"code"`
	UserID    string `json:"userId"`
	UserName  string `json:"userName"`
	UserPhoto string `json:"userPhoto"`
}

func (h *ConnectHandler) GenerateCode(w http.ResponseWriter, r *http.Request) {
	w.Header().Set("Content-Type", "application/json")
	w.Header().Set("Access-Control-Allow-Origin", "*")
	w.Header().Set("Access-Control-Allow-Headers", "Content-Type")

	if r.Method == http.MethodOptions {
		w.WriteHeader(http.StatusOK)
		return
	}

	if r.Method != http.MethodPost {
		http.Error(w, `{"error":"Method not allowed"}`, http.StatusMethodNotAllowed)
		return
	}

	var req GenerateCodeRequest
	if err := json.NewDecoder(r.Body).Decode(&req); err != nil || req.UserID == "" {
		http.Error(w, `{"error":"Invalid request payload, userId is required"}`, http.StatusBadRequest)
		return
	}

	if req.UserName == "" {
		req.UserName = "User"
	}

	codeData := &realtime.ConnectCodeData{
		UserID:    req.UserID,
		UserName:  req.UserName,
		UserPhoto: req.UserPhoto,
	}

	code := h.hub.GenerateConnectCode(codeData)

	resp := GenerateCodeResponse{
		Code:      code,
		UserID:    req.UserID,
		UserName:  req.UserName,
		UserPhoto: req.UserPhoto,
	}
	json.NewEncoder(w).Encode(resp)
}

func (h *ConnectHandler) ResolveCode(w http.ResponseWriter, r *http.Request) {
	w.Header().Set("Content-Type", "application/json")
	w.Header().Set("Access-Control-Allow-Origin", "*")
	w.Header().Set("Access-Control-Allow-Headers", "Content-Type")

	if r.Method == http.MethodOptions {
		w.WriteHeader(http.StatusOK)
		return
	}

	code := r.URL.Query().Get("code")
	if len(code) != 6 {
		http.Error(w, `{"error":"A valid 6-digit code is required"}`, http.StatusBadRequest)
		return
	}

	data, found := h.hub.ResolveConnectCode(code)
	if !found {
		http.Error(w, `{"error":"Connect code not found or expired"}`, http.StatusNotFound)
		return
	}

	json.NewEncoder(w).Encode(map[string]interface{}{
		"code":      data.Code,
		"userId":    data.UserID,
		"userName":  data.UserName,
		"userPhoto": data.UserPhoto,
		"createdAt": data.CreatedAt,
	})
}
