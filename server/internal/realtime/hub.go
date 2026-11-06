package realtime

import (
	"encoding/json"
	"fmt"
	"log"
	"math/rand"
	"strings"
	"sync"
	"time"
)

// PartyRoom maintains participants and state for a Watch Party
type PartyRoom struct {
	ID                 string                       `json:"id"`
	RoomCode           string                       `json:"roomCode"`
	HostID             string                       `json:"hostId"`
	HostName           string                       `json:"hostName"`
	HostPhoto          string                       `json:"hostPhoto"`
	VideoURL           string                       `json:"videoUrl"`
	VideoTitle         string                       `json:"videoTitle"`
	VideoType          string                       `json:"videoType"`
	VideoCategory      string                       `json:"videoCategory"`
	VideoThumbnail     string                       `json:"videoThumbnail"`
	VideoDuration      string                       `json:"videoDuration"`
	VideoDescription   string                       `json:"videoDescription"`
	IsPlaying          bool                         `json:"isPlaying"`
	CurrentPos         float64                      `json:"currentPos"`
	LastActionAt       int64                        `json:"lastActionAt"`
	CreatedAt          int64                        `json:"createdAt"`
	IsPrivate          bool                         `json:"isPrivate"`
	Password           string                       `json:"password,omitempty"`
	MaxParticipants    int                          `json:"maxParticipants"`
	AllowChat          bool                         `json:"allowChat"`
	AllowReactions     bool                         `json:"allowReactions"`
	OnlyHostCanControl bool                         `json:"onlyHostCanControl"`
	Status             string                       `json:"status"` // 'active', 'ended'
	Participants       map[string]*PartyParticipant `json:"participants"`
}

func (r *PartyRoom) ToSummary() *PartyRoomSummary {
	code := r.RoomCode
	if code == "" && len(r.ID) > 6 {
		code = r.ID[len(r.ID)-6:]
	}
	return &PartyRoomSummary{
		RoomID:              r.ID,
		RoomCode:            code,
		HostID:              r.HostID,
		HostName:            r.HostName,
		HostPhoto:           r.HostPhoto,
		ParticipantCount:    len(r.Participants),
		Status:              r.Status,
		VideoTitle:          r.VideoTitle,
		OriginalURL:         r.VideoURL,
		PlayableURL:         r.VideoURL,
		VideoType:           r.VideoType,
		VideoCategory:       r.VideoCategory,
		VideoThumbnail:      r.VideoThumbnail,
		VideoDuration:       r.VideoDuration,
		VideoDescription:    r.VideoDescription,
		IsPlaying:           r.IsPlaying,
		CurrentPosSeconds:   r.CurrentPos,
		CreatedAt:           r.CreatedAt,
		IsPrivate:           r.IsPrivate,
		HasPassword:         r.Password != "",
		MaxParticipants:     r.MaxParticipants,
		AllowChat:           r.AllowChat,
		AllowReactions:      r.AllowReactions,
		OnlyHostCanControl:  r.OnlyHostCanControl,
	}
}

// Hub manages active WebSocket clients, offline queues, calls, and party rooms
type Hub struct {
	mu           sync.RWMutex
	clients           map[string]map[*Client]bool        // Key: UserID -> Set of active device connections
	userPresence      map[string]bool                    // Key: UserID -> Explicit online status (true if in foreground, false if background/offline)
	offlineQueue      map[string][]*QueuedOfflineMessage // Key: Recipient UserID
	offlineStatusQueue map[string][]*QueuedOfflineStatus // Key: Recipient UserID -> buffered status events (e.g. delete_message)
	pendingCalls      map[string]*PendingCall            // Key: Target UserID -> Active incoming call offer
	rooms             map[string]*PartyRoom              // Key: RoomID
	connectCodes      map[string]*ConnectCodeData        // Key: 6-digit code
	userCodes         map[string]string                  // Key: UserID -> 6-digit code
	lastSeenTimes     map[string]int64                  // Key: UserID -> Timestamp (millis) when user went offline

	Register   chan *Client
	Unregister chan *Client
	Broadcast  chan *WebSocketMessage
}

// QueuedOfflineStatus holds undelivered status events (like delete_message) for offline users
type QueuedOfflineStatus struct {
	Message   *WebSocketMessage `json:"message"`
	QueuedAt  time.Time         `json:"queuedAt"`
	ExpiresAt time.Time         `json:"expiresAt"`
}

// NewHub initializes a new Realtime Hub instance
func NewHub() *Hub {
	h := &Hub{
		clients:            make(map[string]map[*Client]bool),
		userPresence:       make(map[string]bool),
		offlineQueue:       make(map[string][]*QueuedOfflineMessage),
		offlineStatusQueue: make(map[string][]*QueuedOfflineStatus),
		pendingCalls:       make(map[string]*PendingCall),
		rooms:        make(map[string]*PartyRoom),
		connectCodes: make(map[string]*ConnectCodeData),
		userCodes:    make(map[string]string),
		lastSeenTimes: make(map[string]int64),
		Register:     make(chan *Client, 256),
		Unregister:   make(chan *Client, 256),
		Broadcast:    make(chan *WebSocketMessage, 4096),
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
			h.userPresence[client.UserID] = true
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
					delete(h.userPresence, client.UserID)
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
	case EventMessageDelivered, EventMessageRead, EventUserTyping:
		h.relayToUser(msg.TargetID, msg)
	case EventUserPresence:
		h.handleUserPresence(msg)
	case EventPresenceQuery:
		h.handlePresenceQuery(msg)
	case EventUserProfileUpdated:
		if msg.TargetID != "" {
			h.relayToUser(msg.TargetID, msg)
		} else {
			h.broadcastToAll(msg, "")
		}
	case EventCallOffer, EventCallAnswer, EventCallCandidate, EventCallRinging, EventCallReject, EventCallEnd, EventCallBusy, EventCallMediaState:
		h.handleCallSignal(msg)
	case EventPartyJoin, EventPartyLeave, EventPartySyncAction, EventPartyChatMessage, EventPartyMeshSignal, EventPartyQueryActive, EventPartyCreated, EventPartyEnded:
		h.handlePartyEvent(msg)
	case EventDeleteMessage:
		h.handleDeleteMessage(msg)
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
	// Fast zero-copy payload decoding
	var chatPayload ChatMessagePayload
	if m, ok := msg.Payload.(map[string]interface{}); ok {
		_ = chatPayload.FromMap(m)
	} else {
		raw, err := json.Marshal(msg.Payload)
		if err != nil {
			return
		}
		if err := json.Unmarshal(raw, &chatPayload); err != nil {
			return
		}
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
		// Deliver immediately to all active sockets of the user with single serialization
		msgData, err := json.Marshal(msg)
		if err == nil {
			for _, c := range targetClients {
				c.SendRaw(msgData)
			}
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

// handleDeleteMessage handles message deletion for everyone, updating in-memory offline queue and buffering for offline peers
func (h *Hub) handleDeleteMessage(msg *WebSocketMessage) {
	targetUserID := msg.TargetID
	var msgID string
	var senderID string

	if pMap, ok := msg.Payload.(map[string]interface{}); ok {
		if targetUserID == "" {
			if r, ok := pMap["recipientId"].(string); ok && r != "" {
				targetUserID = r
			} else if r, ok := pMap["receiverId"].(string); ok && r != "" {
				targetUserID = r
			}
		}
		if id, ok := pMap["messageId"].(string); ok && id != "" {
			msgID = id
		} else if id, ok := pMap["id"].(string); ok && id != "" {
			msgID = id
		}
		if s, ok := pMap["senderId"].(string); ok && s != "" {
			senderID = s
		}
	}

	if targetUserID == "" && msg.TargetID != "" {
		targetUserID = msg.TargetID
	}
	if senderID == "" && msg.SenderID != "" {
		senderID = msg.SenderID
	}

	h.mu.Lock()
	// 1. If the message is currently in the recipient's offline queue, mark it as deleted in the queue!
	if targetUserID != "" && msgID != "" {
		if queue, exists := h.offlineQueue[targetUserID]; exists {
			for _, q := range queue {
				if q.Message != nil && q.Message.ID == msgID {
					q.Message.EncryptedText = "🚫 This message was deleted"
					q.Message.MediaURL = ""
					if q.Message.ExtraData == nil {
						q.Message.ExtraData = make(map[string]interface{})
					}
					q.Message.ExtraData["isDeleted"] = true
					q.Message.ExtraData["deletedAt"] = time.Now().UnixMilli()
					log.Printf("🗑️ In-memory offline message %s marked deleted for user %s", msgID, targetUserID)
				}
			}
		}
	}

	// 2. Check if recipient is online
	clientMap, isOnline := h.clients[targetUserID]
	var targetClients []*Client
	if isOnline && len(clientMap) > 0 {
		for c := range clientMap {
			targetClients = append(targetClients, c)
		}
	}

	// 3. If recipient is offline, buffer the delete event so it delivers as soon as recipient connects!
	if len(targetClients) == 0 && targetUserID != "" {
		queued := &QueuedOfflineStatus{
			Message:   msg,
			QueuedAt:  time.Now(),
			ExpiresAt: time.Now().Add(72 * time.Hour), // 72-hour TTL
		}
		h.offlineStatusQueue[targetUserID] = append(h.offlineStatusQueue[targetUserID], queued)
		log.Printf("📦 Recipient %s offline. Buffered delete_message event for message %s (Total in status queue: %d)",
			targetUserID, msgID, len(h.offlineStatusQueue[targetUserID]))
	}
	h.mu.Unlock()

	// 4. If online, deliver immediately to all connected devices of the user
	if len(targetClients) > 0 {
		data, err := json.Marshal(msg)
		if err == nil {
			for _, c := range targetClients {
				c.SendRaw(data)
			}
			log.Printf("⚡ delete_message event routed live to %s (%d sessions)", targetUserID, len(targetClients))
		}
	}
}

// deliverOfflineMessages flushes queued messages and status events to a newly connected user
func (h *Hub) deliverOfflineMessages(client *Client) {
	h.mu.Lock()
	messages, exists := h.offlineQueue[client.UserID]
	if exists {
		delete(h.offlineQueue, client.UserID)
	}

	statuses, existsStatus := h.offlineStatusQueue[client.UserID]
	if existsStatus {
		delete(h.offlineStatusQueue, client.UserID)
	}
	h.mu.Unlock()

	now := time.Now()

	// 1. Deliver undelivered chat messages
	if len(messages) > 0 {
		log.Printf("📬 Flushing %d offline buffered messages to user %s...", len(messages), client.UserID)
		deliveredPayloads := make([]*ChatMessagePayload, 0, len(messages))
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

	// 2. Deliver buffered status events (e.g. delete_message)
	if len(statuses) > 0 {
		log.Printf("📬 Flushing %d offline buffered status events to user %s...", len(statuses), client.UserID)
		for _, st := range statuses {
			if now.Before(st.ExpiresAt) {
				client.SendJSON(st.Message)
			}
		}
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

		// Clean expired offline status events (e.g. delete_message)
		for userID, queue := range h.offlineStatusQueue {
			var valid []*QueuedOfflineStatus
			for _, item := range queue {
				if now.Before(item.ExpiresAt) {
					valid = append(valid, item)
				} else {
					totalExpired++
				}
			}
			if len(valid) == 0 {
				delete(h.offlineStatusQueue, userID)
			} else {
				h.offlineStatusQueue[userID] = valid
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
			log.Printf("🧹 Cleaned %d expired offline messages & statuses from memory", totalExpired)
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

// handleUserPresence updates the user's online/offline status in Hub state and relays to peers
func (h *Hub) handleUserPresence(msg *WebSocketMessage) {
	var targetUserID string
	var isOnline bool
	var lastSeen int64

	if m, ok := msg.Payload.(map[string]interface{}); ok {
		if u, ok := m["userId"].(string); ok && u != "" {
			targetUserID = u
		}
		if o, ok := m["isOnline"].(bool); ok {
			isOnline = o
		}
		if ls, ok := m["lastSeen"].(float64); ok {
			lastSeen = int64(ls)
		} else if ls, ok := m["lastSeen"].(int64); ok {
			lastSeen = ls
		}
	}
	if targetUserID == "" {
		targetUserID = msg.SenderID
	}
	if targetUserID == "" {
		return
	}

	h.mu.Lock()
	if h.userPresence == nil {
		h.userPresence = make(map[string]bool)
	}
	h.userPresence[targetUserID] = isOnline
	if !isOnline {
		if lastSeen <= 0 {
			lastSeen = time.Now().UnixMilli()
		}
		h.lastSeenTimes[targetUserID] = lastSeen
	} else {
		delete(h.lastSeenTimes, targetUserID)
	}
	h.mu.Unlock()

	// Relay presence update to designated peer or broadcast to connected peers
	if msg.TargetID != "" {
		h.relayToUser(msg.TargetID, msg)
	} else {
		h.broadcastToAll(msg, targetUserID)
	}
}

// handlePresenceQuery checks if target user is currently connected and responds immediately
func (h *Hub) handlePresenceQuery(msg *WebSocketMessage) {
	targetID := msg.TargetID
	if targetID == "" {
		return
	}
	h.mu.RLock()
	clientMap, isConn := h.clients[targetID]
	hasClients := isConn && len(clientMap) > 0
	isOnline := hasClients && h.userPresence[targetID]
	var lastSeen int64
	if !isOnline {
		lastSeen = h.lastSeenTimes[targetID]
		if lastSeen <= 0 {
			lastSeen = time.Now().UnixMilli()
		}
	}
	h.mu.RUnlock()

	h.relayToUser(msg.SenderID, &WebSocketMessage{
		Event:     EventUserPresence,
		SenderID:  targetID,
		TargetID:  msg.SenderID,
		Timestamp: time.Now().UnixMilli(),
		Payload: map[string]interface{}{
			"userId":   targetID,
			"isOnline": isOnline,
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

	// Relay signal directly to all active sockets of target user (single serialization)
	if len(targetClients) > 0 {
		data, err := json.Marshal(msg)
		if err == nil {
			for _, c := range targetClients {
				c.SendRaw(data)
			}
		}
	}
	log.Printf("📞 Call signal '%s' relayed from %s -> %s (%d sessions)", msg.Event, msg.SenderID, targetID, len(targetClients))
}

// ── Watch Party Management ────────────────────────────────────────────────

func (h *Hub) handlePartyEvent(msg *WebSocketMessage) {
	if msg.Event == EventPartyQueryActive {
		activeRooms := h.GetActivePublicRooms()
		h.relayToUser(msg.SenderID, &WebSocketMessage{
			Event:     EventPartyActiveList,
			Timestamp: time.Now().UnixMilli(),
			Payload:   activeRooms,
		})
		return
	}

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
	case EventPartyCreated:
		h.broadcastPartyActiveList()
		h.broadcastToAll(msg, msg.SenderID)
	case EventPartyEnded:
		h.mu.Lock()
		if r, ok := h.rooms[roomID]; ok {
			r.Status = "ended"
			delete(h.rooms, roomID)
		}
		h.mu.Unlock()
		h.broadcastPartyActiveList()
		h.broadcastToAll(msg, msg.SenderID)
	}
}

func (h *Hub) joinPartyRoom(roomID string, p *PartyParticipant, extra map[string]interface{}) {
	h.mu.Lock()
	room, exists := h.rooms[roomID]
	var isNewPublicRoom bool

	if !exists {
		code := roomID
		if strings.HasPrefix(code, "party_") {
			code = strings.TrimPrefix(code, "party_")
		}
		room = &PartyRoom{
			ID:                 roomID,
			RoomCode:           code,
			HostID:             p.UserID,
			HostName:           p.UserName,
			HostPhoto:          p.UserPhoto,
			Status:             "active",
			CreatedAt:          time.Now().UnixMilli(),
			MaxParticipants:    20,
			AllowChat:          true,
			AllowReactions:     true,
			OnlyHostCanControl: false,
			Participants:       make(map[string]*PartyParticipant),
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
			if isPriv, ok := extra["isPrivate"].(bool); ok {
				room.IsPrivate = isPriv
			}
			if pass, ok := extra["password"].(string); ok {
				room.Password = pass
			}
			if hName, ok := extra["userName"].(string); ok && hName != "" {
				room.HostName = hName
			}
			if hPhoto, ok := extra["userPhoto"].(string); ok && hPhoto != "" {
				room.HostPhoto = hPhoto
			}
			if cat, ok := extra["videoCategory"].(string); ok && cat != "" {
				room.VideoCategory = cat
			}
			if thumb, ok := extra["videoThumbnail"].(string); ok && thumb != "" {
				room.VideoThumbnail = thumb
			}
			if dur, ok := extra["videoDuration"].(string); ok && dur != "" {
				room.VideoDuration = dur
			}
			if desc, ok := extra["videoDescription"].(string); ok && desc != "" {
				room.VideoDescription = desc
			}
			if maxP, ok := extra["maxParticipants"].(float64); ok && maxP > 0 {
				room.MaxParticipants = int(maxP)
			}
			if alChat, ok := extra["allowChat"].(bool); ok {
				room.AllowChat = alChat
			}
			if alReact, ok := extra["allowReactions"].(bool); ok {
				room.AllowReactions = alReact
			}
			if onlyHost, ok := extra["onlyHostCanControl"].(bool); ok {
				room.OnlyHostCanControl = onlyHost
			}
			room.LastActionAt = time.Now().UnixMilli()
		}
		h.rooms[roomID] = room
		if !room.IsPrivate {
			isNewPublicRoom = true
		}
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
				if isPriv, ok := extra["isPrivate"].(bool); ok {
					room.IsPrivate = isPriv
				}
				if pass, ok := extra["password"].(string); ok {
					room.Password = pass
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

	// If this was a new public room or participant count changed, broadcast updated active list to lobby
	if isNewPublicRoom || (!room.IsPrivate && len(room.Participants) > 0) {
		h.broadcastPartyActiveList()
	}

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
	h.broadcastPartyActiveList()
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
	if len(roomsToUpdate) > 0 {
		h.broadcastPartyActiveList()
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

	// Handle Host ending room for everyone
	if action.Action == "end_room" {
		if isHost {
			room.Status = "ended"
			delete(h.rooms, roomID)
			h.mu.Unlock()

			h.broadcastToRoom(roomID, msg, "")
			h.broadcastPartyActiveList()
			h.broadcastToAll(&WebSocketMessage{
				Event:     EventPartyEnded,
				RoomID:    roomID,
				Timestamp: time.Now().UnixMilli(),
				Payload: map[string]interface{}{
					"roomId": roomID,
				},
			}, "")
			return
		}
		h.mu.Unlock()
		return
	}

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

// GetActivePublicRooms returns all active, non-private party rooms with participants
func (h *Hub) GetActivePublicRooms() []*PartyRoomSummary {
	h.mu.RLock()
	defer h.mu.RUnlock()

	var result []*PartyRoomSummary
	for _, room := range h.rooms {
		if !room.IsPrivate && room.Status == "active" && len(room.Participants) > 0 {
			result = append(result, room.ToSummary())
		}
	}
	return result
}

// ResolvePartyByCode returns room summary by 6-digit party code
func (h *Hub) ResolvePartyByCode(code string) (*PartyRoomSummary, bool) {
	h.mu.RLock()
	defer h.mu.RUnlock()

	for _, room := range h.rooms {
		if (room.RoomCode == code || room.ID == "party_"+code) && room.Status == "active" && len(room.Participants) > 0 {
			return room.ToSummary(), true
		}
	}
	return nil, false
}

// broadcastPartyActiveList broadcasts the fresh list of active public rooms to all clients
func (h *Hub) broadcastPartyActiveList() {
	activeRooms := h.GetActivePublicRooms()
	h.broadcastToAll(&WebSocketMessage{
		Event:     EventPartyActiveList,
		Timestamp: time.Now().UnixMilli(),
		Payload:   activeRooms,
	}, "")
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

	if len(targetClients) == 0 {
		return
	}

	data, err := json.Marshal(msg)
	if err != nil {
		return
	}
	for _, c := range targetClients {
		c.SendRaw(data)
	}
}

func (h *Hub) relayToUser(targetUserID string, msg *WebSocketMessage) {
	if targetUserID == "" {
		return
	}
	h.mu.RLock()
	clientMap, online := h.clients[targetUserID]
	if !online || len(clientMap) == 0 {
		h.mu.RUnlock()
		return
	}
	targetClients := make([]*Client, 0, len(clientMap))
	for c := range clientMap {
		targetClients = append(targetClients, c)
	}
	h.mu.RUnlock()

	data, err := json.Marshal(msg)
	if err != nil {
		return
	}
	for _, c := range targetClients {
		c.SendRaw(data)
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

	if len(targetClients) == 0 {
		return
	}

	data, err := json.Marshal(msg)
	if err != nil {
		return
	}
	for _, c := range targetClients {
		c.SendRaw(data)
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
