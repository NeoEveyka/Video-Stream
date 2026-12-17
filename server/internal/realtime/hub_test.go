package realtime

import (
	"crypto/hmac"
	"crypto/sha256"
	"encoding/base64"
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"testing"
	"time"
)

func TestHubMultiDeviceAndParty(t *testing.T) {
	hub := NewHub()
	go hub.Run()

	c1 := &Client{
		Hub:      hub,
		UserID:   "user_1",
		UserName: "PC User",
		Send:     make(chan []byte, 10),
	}
	c2 := &Client{
		Hub:      hub,
		UserID:   "user_1",
		UserName: "Phone User",
		Send:     make(chan []byte, 10),
	}

	// Register c1
	hub.Register <- c1
	time.Sleep(20 * time.Millisecond)

	// Create party room
	hub.joinPartyRoom("party_1001", &PartyParticipant{
		UserID:   "user_1",
		UserName: "PC User",
		IsHost:   true,
	}, map[string]interface{}{
		"videoUrl":   "https://example.com/stream.mp4",
		"videoTitle": "Sample",
	})

	// Register c2 (same user on phone)
	hub.Register <- c2
	time.Sleep(20 * time.Millisecond)

	// Verify room still exists and has user_1
	hub.mu.RLock()
	room, exists := hub.rooms["party_1001"]
	hub.mu.RUnlock()

	if !exists || room == nil {
		t.Fatalf("Room should exist after second device connects")
	}

	// Unregister c1 (one device closes)
	hub.Unregister <- c1
	time.Sleep(20 * time.Millisecond)

	// Room should NOT be destroyed because c2 is still online
	hub.mu.RLock()
	roomAfter, existsAfter := hub.rooms["party_1001"]
	hub.mu.RUnlock()

	if !existsAfter || roomAfter == nil {
		t.Fatalf("Room should NOT be destroyed when only one device disconnects")
	}

	// Unregister c2
	hub.Unregister <- c2
	time.Sleep(20 * time.Millisecond)

	hub.mu.RLock()
	_, existsFinal := hub.rooms["party_1001"]
	hub.mu.RUnlock()

	if existsFinal {
		t.Fatalf("Room should be cleaned up after all devices disconnect")
	}
}

func makeTestJWT(t *testing.T, secret string, claims map[string]interface{}) string {
	t.Helper()
	hdrBytes, _ := json.Marshal(map[string]string{"alg": "HS256", "typ": "JWT"})
	payBytes, _ := json.Marshal(claims)
	h := base64.RawURLEncoding.EncodeToString(hdrBytes)
	p := base64.RawURLEncoding.EncodeToString(payBytes)
	mac := hmac.New(sha256.New, []byte(secret))
	mac.Write([]byte(h + "." + p))
	s := base64.RawURLEncoding.EncodeToString(mac.Sum(nil))
	return h + "." + p + "." + s
}

func TestServeWsJWTAuth(t *testing.T) {
	t.Setenv("JWT_SECRET", "test-secret-key")
	hub := NewHub()
	go hub.Run()

	// 1. Missing token -> 401
	req := httptest.NewRequest("GET", "/ws?userId=spoofed", nil)
	rec := httptest.NewRecorder()
	ServeWs(hub, rec, req)
	if rec.Code != http.StatusUnauthorized {
		t.Fatalf("expected 401 for missing token, got %d", rec.Code)
	}

	// 2. Invalid signature -> 401
	badTok := makeTestJWT(t, "wrong-secret", map[string]interface{}{
		"uid": "usr_1",
		"exp": time.Now().Add(time.Hour).Unix(),
	})
	req2 := httptest.NewRequest("GET", "/ws?token="+badTok, nil)
	rec2 := httptest.NewRecorder()
	ServeWs(hub, rec2, req2)
	if rec2.Code != http.StatusUnauthorized {
		t.Fatalf("expected 401 for invalid token, got %d", rec2.Code)
	}

	// 3. Valid token verifies uid claim
	goodTok := makeTestJWT(t, "test-secret-key", map[string]interface{}{
		"uid":  "usr_verified",
		"name": "Alice",
		"exp":  time.Now().Add(time.Hour).Unix(),
	})
	claims, err := verifyWorkerJWT(goodTok, "test-secret-key")
	if err != nil || claims.UID != "usr_verified" {
		t.Fatalf("expected verified uid usr_verified, got err=%v claims=%+v", err, claims)
	}
}
