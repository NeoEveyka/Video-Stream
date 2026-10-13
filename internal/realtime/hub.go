package realtime

import (
	"encoding/json"
	"fmt"
	"log"
	"math/rand"
	"sync"
	"time"
)

// PartyRoom maintains participants and state for a Watch Party
type PartyRoom struct {
	ID           string                       `json:"id"`
	HostID       string                       `json:"hostId"`
	VideoURL     string                       `json:"videoUrl"`
	VideoTitle   string                       `json:"videoTitle"`
	VideoType    string                       `json:"videoType"`
	IsPlaying    bool                         `json:"isPlaying"`
	CurrentPos   float64                      `json:"currentPos"`
	LastActionAt int64                        `json:"lastActionAt"`
	Participants map[string]*PartyParticipant `json:"participants"`
}

// Hub manages active WebSocket clients, offline queues, calls, and party rooms
type Hub struct {
	mu           sync.RWMutex
	clients      map[string]map[*Client]bool        // Key: UserID -> Set of active device connections
	offlineQueue map[string][]*QueuedOfflineMessage // Key: Recipient UserID
	pendingCalls map[string]*PendingCall            // Key: Target UserID -> Active incoming call offer
	rooms        map[string]*PartyRoom              // Key: RoomID
	connectCodes map[string]*ConnectCodeData        // Key: 6-digit code
	userCodes    map[string]string                  // Key: UserID -> 6-digit code
	lastSeenTimes map[string]int64                  // Key: UserID -> Timestamp (millis) when user went offline

	Register   chan *Client
	Unregister chan *Client
	Broadcast  chan *WebSocketMessage
}

// NewHub initializes a new Realtime Hub instance
func NewHub() *Hub {
	h := &Hub{
		clients:      make(map[string]map[*Client]bool),
		offlineQueue: make(map[string][]*QueuedOfflineMessage),
		pendingCalls: make(map[string]*PendingCall),
		rooms:        make(map[string]*PartyRoom),
		connectCodes: make(map[string]*ConnectCodeData),
		userCodes:    make(map[string]string),
		lastSeenTimes: make(map[string]int64),
		Register:     make(chan *Client),
		Unregister:   make(chan *Client),
		Broadcast:    make(chan *WebSocketMessage),
	}

	// Periodically prune expired offline messages every 15 minutes
	go h.startOfflineQueueCleaner(15 * time.Minute)

	return h
}

// Run executes the main Hub event loop
func (h *Hub) Run() {
	for {
		select {
		case client := <-h.Register:
			h.mu.Lock()
			if _, ok := h.clients[client.UserID]; !ok {
				h.clients[client.UserID] = make(map[*Client]bool)
			}
			h.clients[client.UserID][client] = true
			delete(h.lastSeenTimes, client.UserID)
			totalActive := len(h.clients[client.UserID])
			h.mu.Unlock()

			log.Printf("👤 User connected to Realtime Hub: %s (%s) [Active sessions: %d]", client.UserName, client.UserID, totalActive)

			// Deliver any buffered offline messages & pending call offers
			go h.deliverOfflineMessages(client)
			go h.deliverPendingCalls(client)

		case client := <-h.Unregister:
			h.mu.Lock()
			var userFullyDisconnected bool
			if clientMap, ok := h.clients[client.UserID]; ok {
				delete(clientMap, client)
				if len(clientMap) == 0 {
					delete(h.clients, client.UserID)
					h.lastSeenTimes[client.UserID] = time.Now().UnixMilli()
					userFullyDisconnected = true
					log.Printf("👋 User completely disconnected from Realtime Hub: %s", client.UserID)
				} else {
					log.Printf("📱 One device disconnected for user %s (%d active sessions remaining)", client.UserID, len(clientMap))
				}
			}
			h.mu.Unlock()

			// Auto leave any party rooms only if user has no remaining active sessions
			if userFullyDisconnected {
				go h.handleUserDisconnectFromParty(client.UserID)
				// Automatically broadcast offline status to all connected peers
				go h.broadcastToAll(&WebSocketMessage{
					Event:     EventUserPresence,
					SenderID:  client.UserID,
					Timestamp: time.Now().UnixMilli(),
					Payload: map[string]interface{}{
						"userId":   client.UserID,
						"isOnline": false,
						"lastSeen": time.Now().UnixMilli(),
					},
				}, client.UserID)
			}

		case msg := <-h.Broadcast:
			h.HandleMessage(msg)
		}
	}
}

// HandleMessage routes messages to their specific handlers
func (h *Hub) HandleMessage(msg *WebSocketMessage) {
	switch msg.Event {
	case EventChatMessage:
		h.handleChatMessage(msg)
	case EventMessageDelivered, EventMessageRead, EventUserTyping, EventUserPresence:
		h.relayToUser(msg.TargetID, msg)
	case EventPresenceQuery:
		h.handlePresenceQuery(msg)
	case EventUserProfileUpdated:
		if msg.TargetID != "" {
			h.relayToUser(msg.TargetID, msg)
		} else {
			h.broadcastToAll(msg, msg.SenderID)
		}
	case EventCallOffer, EventCallAnswer, EventCallCandidate, EventCallRinging, EventCallReject, EventCallEnd, EventCallBusy, EventCallMediaState:
		h.handleCallSignal(msg)
	case EventPartyJoin, EventPartyLeave, EventPartySyncAction, EventPartyChatMessage, EventPartyMeshSignal:
		h.handlePartyEvent(msg)
	case EventPing:
		h.relayToUser(msg.SenderID, &WebSocketMessage{
			Event:     EventPong,
			Timestamp: time.Now().UnixMilli(),
		})
	default:
		// Forward any generic/custom status event (e.g. disappearing_timer, toggle_reaction, delete_message)
		if msg.TargetID != "" {
			h.relayToUser(msg.TargetID, msg)
		} else {
			h.broadcastToAll(msg, msg.SenderID)
		}
	}
}

// ── Chat & Offline Queue ───────────────────────────────────────────────────

func (h *Hub) handleChatMessage(msg *WebSocketMessage) {
	// Parse payload into ChatMessagePayload
	raw, err := json.Marshal(msg.Payload)
	if err != nil {
		return
	}
	var chatPayload ChatMessagePayload
	if err := json.Unmarshal(raw, &chatPayload); err != nil {
		return
	}

	recipientID := chatPayload.RecipientID
	if recipientID == "" {
		recipientID = msg.TargetID
		chatPayload.RecipientID = recipientID
	}

	h.mu.RLock()
	clientMap, isOnline := h.clients[recipientID]
	var targetClients []*Client
	if isOnline && len(clientMap) > 0 {
		for c := range clientMap {
			targetClients = append(targetClients, c)
		}
	}
	h.mu.RUnlock()

	if len(targetClients) > 0 {
		// Deliver immediately to all active sockets of the user
		for _, c := range targetClients {
			c.SendJSON(msg)
		}
		log.Printf("⚡ Encrypted Chat routed directly to online user: %s -> %s (%d sessions)", chatPayload.SenderID, recipientID, len(targetClients))

		// Acknowledge to sender that it is received & sent via server (Single Tick Sent)
		h.relayToUser(chatPayload.SenderID, &WebSocketMessage{
			Event:     EventMessageSent,
			SenderID:  recipientID,
			TargetID:  chatPayload.SenderID,
			Timestamp: time.Now().UnixMilli(),
			Payload: map[string]interface{}{
				"id":     chatPayload.ID,
				"chatId": chatPayload.ChatID,
				"status": "sent",
			},
		})
	} else {
		// User is offline: Buffer in temporary queue for later delivery
		h.mu.Lock()
		queued := &QueuedOfflineMessage{
			Message:   &chatPayload,
			QueuedAt:  time.Now(),
			ExpiresAt: time.Now().Add(72 * time.Hour), // 72-hour TTL
		}
		h.offlineQueue[recipientID] = append(h.offlineQueue[recipientID], queued)
		queueCount := len(h.offlineQueue[recipientID])
		h.mu.Unlock()

		// Acknowledge to sender that it is received & held in server offline buffer (Single Tick Sent)
		h.relayToUser(chatPayload.SenderID, &WebSocketMessage{
			Event:     EventMessageSent,
			SenderID:  recipientID,
			TargetID:  chatPayload.SenderID,
			Timestamp: time.Now().UnixMilli(),
			Payload: map[string]interface{}{
				"id":     chatPayload.ID,
				"chatId": chatPayload.ChatID,
				"status": "sent",
			},
		})
		log.Printf("📦 Recipient %s offline. Message %s buffered in memory (Total in queue: %d)", recipientID, chatPayload.ID, queueCount)
	}
}

// deliverOfflineMessages flushes queued messages to a newly connected user
func (h *Hub) deliverOfflineMessages(client *Client) {
	h.mu.Lock()
	messages, exists := h.offlineQueue[client.UserID]
	if !exists || len(messages) == 0 {
		h.mu.Unlock()
		return
	}
	delete(h.offlineQueue, client.UserID)
	h.mu.Unlock()

	log.Printf("📬 Flushing %d offline buffered messages to user %s...", len(messages), client.UserID)

	deliveredPayloads := make([]*ChatMessagePayload, 0, len(messages))
	now := time.Now()
	for _, q := range messages {
		if now.Before(q.ExpiresAt) {
			deliveredPayloads = append(deliveredPayloads, q.Message)
		}
	}

	if len(deliveredPayloads) > 0 {
		client.SendJSON(&WebSocketMessage{
			Event:     EventOfflineDelivered,
			TargetID:  client.UserID,
			Timestamp: time.Now().UnixMilli(),
			Payload:   deliveredPayloads,
		})
	}
}

// startOfflineQueueCleaner removes expired messages and calls every interval
func (h *Hub) startOfflineQueueCleaner(interval time.Duration) {
	ticker := time.NewTicker(interval)
	for range ticker.C {
		h.mu.Lock()
		now := time.Now()
		totalExpired := 0
		for userID, queue := range h.offlineQueue {
			var valid []*QueuedOfflineMessage
			for _, item := range queue {
				if now.Before(item.ExpiresAt) {
					valid = append(valid, item)
				} else {
					totalExpired++
				}
			}
			if len(valid) == 0 {
				delete(h.offlineQueue, userID)
			} else {
				h.offlineQueue[userID] = valid
			}
		}

		// Clean expired pending call offers
		for userID, pending := range h.pendingCalls {
			if now.After(pending.ExpiresAt) {
				delete(h.pendingCalls, userID)
			}
		}
		h.mu.Unlock()
		if totalExpired > 0 {
			log.Printf("🧹 Cleaned %d expired offline messages from memory", totalExpired)
		}
	}
}

// deliverPendingCalls delivers any buffered call offer when callee connects via push
func (h *Hub) deliverPendingCalls(client *Client) {
	h.mu.Lock()
	pending, exists := h.pendingCalls[client.UserID]
	if !exists {
		h.mu.Unlock()
		return
	}
	if time.Now().After(pending.ExpiresAt) {
		delete(h.pendingCalls, client.UserID)
		h.mu.Unlock()
		return
	}
	delete(h.pendingCalls, client.UserID)
	h.mu.Unlock()

	log.Printf("📞 Delivering buffered call offer to newly connected user %s (caller: %s)", client.UserID, pending.OfferMessage.SenderID)
	client.SendJSON(pending.OfferMessage)
}

// handlePresenceQuery checks if target user is currently connected and responds immediately
func (h *Hub) handlePresenceQuery(msg *WebSocketMessage) {
	targetID := msg.TargetID
	if targetID == "" {
		return
	}
	h.mu.RLock()
	clientMap, isOnline := h.clients[targetID]
	hasActive := isOnline && len(clientMap) > 0
	var lastSeen int64
	if !hasActive {
		lastSeen = h.lastSeenTimes[targetID]
	}
	h.mu.RUnlock()

	h.relayToUser(msg.SenderID, &WebSocketMessage{
		Event:     EventUserPresence,
		SenderID:  targetID,
		TargetID:  msg.SenderID,
		Timestamp: time.Now().UnixMilli(),
		Payload: map[string]interface{}{
			"userId":   targetID,
			"isOnline": hasActive,
			"lastSeen": lastSeen,
		},
	})
}

// ── WebRTC Call Signaling (Audio & Video) ──────────────────────────────────

func (h *Hub) handleCallSignal(msg *WebSocketMessage) {
	targetID := msg.TargetID
	if targetID == "" {
		return
	}

	h.mu.RLock()
	clientMap, isOnline := h.clients[targetID]
	var targetClients []*Client
	if isOnline && len(clientMap) > 0 {
		for c := range clientMap {
			targetClients = append(targetClients, c)
		}
	}
	h.mu.RUnlock()

	if len(targetClients) == 0 {
		// Target user is offline: buffer call offer so when target's device connects via FCM push, call is delivered
		if msg.Event == EventCallOffer {
			h.mu.Lock()
			if h.pendingCalls == nil {
				h.pendingCalls = make(map[string]*PendingCall)
			}
			h.pendingCalls[targetID] = &PendingCall{
				OfferMessage: msg,
				CreatedAt:    time.Now(),
				ExpiresAt:    time.Now().Add(45 * time.Second),
			}
			h.mu.Unlock()
			log.Printf("📞 Call offer from %s to offline user %s buffered (waiting for client connection via push)", msg.SenderID, targetID)
		}
		return
	}

	// If call was ended or rejected, remove any pending call buffer for this user
	if msg.Event == EventCallEnd || msg.Event == EventCallReject {
		h.mu.Lock()
		delete(h.pendingCalls, targetID)
		delete(h.pendingCalls, msg.SenderID)
		h.mu.Unlock()
	}

	// Relay signal directly to all active sockets of target user
	for _, c := range targetClients {
		c.SendJSON(msg)
	}
	log.Printf("📞 Call signal '%s' relayed from %s -> %s (%d sessions)", msg.Event, msg.SenderID, targetID, len(targetClients))
}

// ── Watch Party Management ────────────────────────────────────────────────

func (h *Hub) handlePartyEvent(msg *WebSocketMessage) {
	roomID := msg.RoomID
	if roomID == "" {
		return
	}

	switch msg.Event {
	case EventPartyJoin:
		var participant PartyParticipant
		raw, _ := json.Marshal(msg.Payload)
		if err := json.Unmarshal(raw, &participant); err == nil {
			var extra map[string]interface{}
			_ = json.Unmarshal(raw, &extra)
			h.joinPartyRoom(roomID, &participant, extra)
		}
	case EventPartyLeave:
		h.leavePartyRoom(roomID, msg.SenderID)
	case EventPartySyncAction:
		h.syncPartyAction(roomID, msg)
	case EventPartyChatMessage:
		h.broadcastToRoom(roomID, msg, msg.SenderID)
	case EventPartyMeshSignal:
		// WebRTC mesh signaling between participants in the room
		if msg.TargetID != "" {
			h.relayToUser(msg.TargetID, msg)
		} else {
			h.broadcastToRoom(roomID, msg, msg.SenderID)
		}
	}
}

func (h *Hub) joinPartyRoom(roomID string, p *PartyParticipant, extra map[string]interface{}) {
	h.mu.Lock()
	room, exists := h.rooms[roomID]
	if !exists {
		room = &PartyRoom{
			ID:           roomID,
			HostID:       p.UserID,
			Participants: make(map[string]*PartyParticipant),
		}
		p.IsHost = true
		p.CanControl = true
		if extra != nil {
			if vUrl, ok := extra["videoUrl"].(string); ok && vUrl != "" {
				room.VideoURL = vUrl
			}
			if vTitle, ok := extra["videoTitle"].(string); ok && vTitle != "" {
				room.VideoTitle = vTitle
			}
			if vType, ok := extra["videoType"].(string); ok && vType != "" {
				room.VideoType = vType
			}
			if isPlaying, ok := extra["isPlaying"].(bool); ok {
				room.IsPlaying = isPlaying
			}
			if pos, ok := extra["positionSeconds"].(float64); ok {
				room.CurrentPos = pos
			}
			room.LastActionAt = time.Now().UnixMilli()
		}
		h.rooms[roomID] = room
	} else {
		if p.UserID == room.HostID {
			p.IsHost = true
			p.CanControl = true
		} else if existingP, hasP := room.Participants[p.UserID]; hasP {
			p.CanControl = existingP.CanControl
			p.IsHost = existingP.IsHost
		}
		if extra != nil {
			if p.IsHost || room.HostID == p.UserID {
				if vUrl, ok := extra["videoUrl"].(string); ok && vUrl != "" {
					room.VideoURL = vUrl
				}
				if vTitle, ok := extra["videoTitle"].(string); ok && vTitle != "" {
					room.VideoTitle = vTitle
				}
				if vType, ok := extra["videoType"].(string); ok && vType != "" {
					room.VideoType = vType
				}
			}
		}
	}

	room.Participants[p.UserID] = p
	partList := make([]*PartyParticipant, 0, len(room.Participants))
	for _, participant := range room.Participants {
		partList = append(partList, participant)
	}

	// Capture live room sync state to send to newly joined participant
	var syncMsg *WebSocketMessage
	if room.VideoURL != "" {
		currentPos := room.CurrentPos
		if room.IsPlaying && room.LastActionAt > 0 {
			elapsed := float64(time.Now().UnixMilli()-room.LastActionAt) / 1000.0
			currentPos += elapsed
		}
		syncMsg = &WebSocketMessage{
			Event:     EventPartySyncAction,
			RoomID:    roomID,
			Timestamp: time.Now().UnixMilli(),
			Payload: map[string]interface{}{
				"action":          "sync_init",
				"isPlaying":       room.IsPlaying,
				"positionSeconds": currentPos,
				"videoUrl":        room.VideoURL,
				"videoTitle":      room.VideoTitle,
				"videoType":       room.VideoType,
				"senderId":        room.HostID,
			},
		}
	}
	h.mu.Unlock()

	// Broadcast updated participants list to everyone in the room
	h.broadcastToRoom(roomID, &WebSocketMessage{
		Event:     "party_participants_update",
		RoomID:    roomID,
		Timestamp: time.Now().UnixMilli(),
		Payload:   partList,
	}, "")

	// Relay live video state immediately to newly joined user
	if syncMsg != nil {
		h.relayToUser(p.UserID, syncMsg)
		log.Printf("🎬 Synced live watch party state to %s (video: %s, pos: %.1fs, playing: %v)", p.UserID, room.VideoTitle, room.CurrentPos, room.IsPlaying)
	}
}

func (h *Hub) leavePartyRoom(roomID string, userID string) {
	h.mu.Lock()
	room, exists := h.rooms[roomID]
	if !exists {
		h.mu.Unlock()
		return
	}
	delete(room.Participants, userID)
	isEmpty := len(room.Participants) == 0
	if isEmpty {
		delete(h.rooms, roomID)
	}
	h.mu.Unlock()

	if !isEmpty {
		h.broadcastToRoom(roomID, &WebSocketMessage{
			Event:     "party_user_left",
			RoomID:    roomID,
			SenderID:  userID,
			Timestamp: time.Now().UnixMilli(),
		}, userID)
	}
}

func (h *Hub) handleUserDisconnectFromParty(userID string) {
	h.mu.Lock()
	// If the user still has another active device connection, don't leave party
	if clientMap, ok := h.clients[userID]; ok && len(clientMap) > 0 {
		h.mu.Unlock()
		return
	}
	var roomsToUpdate []string
	for roomID, room := range h.rooms {
		if _, ok := room.Participants[userID]; ok {
			delete(room.Participants, userID)
			if len(room.Participants) == 0 {
				delete(h.rooms, roomID)
			} else {
				roomsToUpdate = append(roomsToUpdate, roomID)
			}
		}
	}
	h.mu.Unlock()

	for _, roomID := range roomsToUpdate {
		h.broadcastToRoom(roomID, &WebSocketMessage{
			Event:     "party_user_left",
			RoomID:    roomID,
			SenderID:  userID,
			Timestamp: time.Now().UnixMilli(),
		}, userID)
	}
}

func (h *Hub) syncPartyAction(roomID string, msg *WebSocketMessage) {
	h.mu.Lock()
	room, ok := h.rooms[roomID]
	if !ok {
		h.mu.Unlock()
		return
	}

	raw, _ := json.Marshal(msg.Payload)
	var action PartyActionPayload
	_ = json.Unmarshal(raw, &action)

	isHost := (msg.SenderID == room.HostID)
	senderParticipant, hasSender := room.Participants[msg.SenderID]
	canControl := isHost || (hasSender && (senderParticipant.IsHost || senderParticipant.CanControl))

	// Handle Host granting / revoking control permission
	if action.Action == "grant_control" || action.Action == "revoke_control" {
		if isHost && action.TargetUserID != "" {
			if target, found := room.Participants[action.TargetUserID]; found {
				target.CanControl = (action.Action == "grant_control")
			}
			// Build updated participants list
			partList := make([]*PartyParticipant, 0, len(room.Participants))
			for _, p := range room.Participants {
				partList = append(partList, p)
			}
			h.mu.Unlock()

			// Broadcast updated participants list immediately to all
			h.broadcastToRoom(roomID, &WebSocketMessage{
				Event:     "party_participants_update",
				RoomID:    roomID,
				Timestamp: time.Now().UnixMilli(),
				Payload:   partList,
			}, "")
			// Also forward the permission event
			h.broadcastToRoom(roomID, msg, "")
			return
		}
		h.mu.Unlock()
		return
	}

	// For playback actions (play, pause, seek, change_video), verify control permissions
	if !canControl {
		h.mu.Unlock()
		log.Printf("⚠️ Rejected unauthorized party sync action '%s' from user %s in room %s", action.Action, msg.SenderID, roomID)
		return
	}

	room.IsPlaying = action.IsPlaying
	room.CurrentPos = action.PositionSeconds
	room.LastActionAt = time.Now().UnixMilli()
	if action.VideoURL != "" {
		room.VideoURL = action.VideoURL
		room.VideoTitle = action.VideoTitle
		room.VideoType = action.VideoType
	}
	h.mu.Unlock()

	// Broadcast sync action to all other participants in the room
	h.broadcastToRoom(roomID, msg, msg.SenderID)
}

func (h *Hub) broadcastToRoom(roomID string, msg *WebSocketMessage, excludeUserID string) {
	h.mu.RLock()
	room, ok := h.rooms[roomID]
	if !ok {
		h.mu.RUnlock()
		return
	}
	var targetClients []*Client
	for userID := range room.Participants {
		if userID != excludeUserID {
			if clientMap, online := h.clients[userID]; online {
				for c := range clientMap {
					targetClients = append(targetClients, c)
				}
			}
		}
	}
	h.mu.RUnlock()

	for _, c := range targetClients {
		c.SendJSON(msg)
	}
}

func (h *Hub) relayToUser(targetUserID string, msg *WebSocketMessage) {
	if targetUserID == "" {
		return
	}
	h.mu.RLock()
	clientMap, online := h.clients[targetUserID]
	var targetClients []*Client
	if online && len(clientMap) > 0 {
		for c := range clientMap {
			targetClients = append(targetClients, c)
		}
	}
	h.mu.RUnlock()

	for _, c := range targetClients {
		c.SendJSON(msg)
	}
}

func (h *Hub) broadcastToAll(msg *WebSocketMessage, excludeUserID string) {
	h.mu.RLock()
	var targetClients []*Client
	for uid, clientMap := range h.clients {
		if uid != "" && uid != excludeUserID {
			for c := range clientMap {
				targetClients = append(targetClients, c)
			}
		}
	}
	h.mu.RUnlock()

	for _, c := range targetClients {
		c.SendJSON(msg)
	}
}

// ── Connect Codes (6-Digit Peer Discovery) ─────────────────────────────────

func (h *Hub) GenerateConnectCode(user *ConnectCodeData) string {
	h.mu.Lock()
	defer h.mu.Unlock()

	// If user already has a code, return existing
	if existingCode, ok := h.userCodes[user.UserID]; ok {
		return existingCode
	}

	// Generate a unique 6-digit numeric code
	r := rand.New(rand.NewSource(time.Now().UnixNano()))
	var code string
	for {
		code = fmt.Sprintf("%06d", r.Intn(900000)+100000)
		if _, exists := h.connectCodes[code]; !exists {
			break
		}
	}

	user.Code = code
	user.CreatedAt = time.Now()
	h.connectCodes[code] = user
	h.userCodes[user.UserID] = code

	log.Printf("🔑 Generated Connect Code %s for user %s", code, user.UserID)
	return code
}

func (h *Hub) ResolveConnectCode(code string) (*ConnectCodeData, bool) {
	h.mu.RLock()
	defer h.mu.RUnlock()
	data, exists := h.connectCodes[code]
	return data, exists
}
