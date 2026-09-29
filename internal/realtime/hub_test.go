package realtime

import (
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
