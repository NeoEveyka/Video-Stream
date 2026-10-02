package realtime

import "time"

// Event types sent over WebSocket
const (
	// Chat events
	EventChatMessage          = "chat_message"
	EventMessageSent          = "message_sent"
	EventMessageDelivered    = "message_delivered"
	EventMessageRead         = "message_read"
	EventOfflineDelivered    = "offline_messages_delivered"
	EventUserTyping          = "user_typing"
	EventUserPresence        = "user_presence"
	EventPresenceQuery       = "presence_query"
	EventUserProfileUpdated   = "user_profile_updated"

	// Call events (WebRTC 1-on-1 Audio & Video)
	EventCallOffer           = "call_offer"
	EventCallAnswer          = "call_answer"
	EventCallCandidate       = "call_candidate"
	EventCallRinging         = "call_ringing"
	EventCallReject          = "call_reject"
	EventCallEnd             = "call_end"
	EventCallBusy            = "call_busy"
	EventCallMediaState      = "call_media_state"

	// Party Mode events
	EventPartyJoin           = "party_join"
	EventPartyLeave          = "party_leave"
	EventPartySyncAction     = "party_sync_action" // play, pause, seek, change_video
	EventPartyChatMessage    = "party_chat_message"
	EventPartyMeshSignal     = "party_mesh_signal" // WebRTC mesh between party members

	// System / Ping events
	EventPing                = "ping"
	EventPong                = "pong"
	EventError               = "error"
)

// WebSocketMessage represents the universal envelope for all realtime messages
type WebSocketMessage struct {
	Event     string      `json:"event"`
	SenderID  string      `json:"senderId,omitempty"`
	TargetID  string      `json:"targetId,omitempty"`
	RoomID    string      `json:"roomId,omitempty"`
	Timestamp int64       `json:"timestamp"`
	Payload   interface{} `json:"payload"`
}

// ChatMessagePayload represents an encrypted 1-on-1 chat message
type ChatMessagePayload struct {
	ID             string `json:"id"`
	ChatID         string `json:"chatId"`
	SenderID       string `json:"senderId"`
	SenderName     string `json:"senderName"`
	SenderPhoto    string `json:"senderPhoto,omitempty"`
	RecipientID    string `json:"recipientId"`
	EncryptedText  string `json:"encryptedText"` // E2EE encrypted ciphertext
	Type           string `json:"type"`          // text, image, video, audio, file
	MediaURL       string `json:"mediaUrl,omitempty"`
	ThumbnailURL   string `json:"thumbnailUrl,omitempty"`
	FileName       string `json:"fileName,omitempty"`
	FileSize       int64  `json:"fileSize,omitempty"`
	DurationMs     int    `json:"durationMs,omitempty"`
	ReplyToID      string `json:"replyToId,omitempty"`
	CreatedAt      int64  `json:"createdAt"`
}

// QueuedOfflineMessage holds an undelivered message while recipient is offline
type QueuedOfflineMessage struct {
	Message    *ChatMessagePayload `json:"message"`
	QueuedAt   time.Time           `json:"queuedAt"`
	ExpiresAt  time.Time           `json:"expiresAt"`
}

// PendingCall holds an active call offer for a recipient while they connect via push notification
type PendingCall struct {
	OfferMessage *WebSocketMessage `json:"offerMessage"`
	CreatedAt    time.Time         `json:"createdAt"`
	ExpiresAt    time.Time         `json:"expiresAt"`
}

// CallSignalPayload represents WebRTC signaling for audio/video calls
type CallSignalPayload struct {
	CallID     string      `json:"callId"`
	CallType   string      `json:"callType"` // audio, video
	CallerID   string      `json:"callerId"`
	CallerName string      `json:"callerName"`
	CallerPhoto string     `json:"callerPhoto,omitempty"`
	CalleeID   string      `json:"calleeId"`
	SDP        string      `json:"sdp,omitempty"`
	SDPType    string      `json:"sdpType,omitempty"` // offer, answer
	Candidate  interface{} `json:"candidate,omitempty"`
	Reason     string      `json:"reason,omitempty"`
}

// CallMediaStatePayload represents mic/cam mute/unmute state synchronization
type CallMediaStatePayload struct {
	CallID       string `json:"callId"`
	IsAudioMuted bool   `json:"isAudioMuted"`
	IsVideoOff   bool   `json:"isVideoOff"`
}

// PartyActionPayload represents Watch Party controls
type PartyActionPayload struct {
	RoomID          string  `json:"roomId"`
	Action          string  `json:"action"` // play, pause, seek, change_video, grant_control, revoke_control
	PositionSeconds float64 `json:"positionSeconds"`
	IsPlaying       bool    `json:"isPlaying"`
	VideoURL        string  `json:"videoUrl,omitempty"`
	VideoTitle      string  `json:"videoTitle,omitempty"`
	VideoType       string  `json:"videoType,omitempty"`
	SenderID        string  `json:"senderId"`
	SenderName      string  `json:"senderName"`
	TargetUserID    string  `json:"targetUserId,omitempty"`
	CanControl      bool    `json:"canControl,omitempty"`
}

// PartyParticipant represents a user in a watch party room
type PartyParticipant struct {
	UserID       string `json:"userId"`
	UserName     string `json:"userName"`
	UserPhoto    string `json:"userPhoto"`
	IsHost       bool   `json:"isHost"`
	CanControl   bool   `json:"canControl"` // Whether participant is permitted to play/pause/seek/change video
	IsAudioMuted bool   `json:"isAudioMuted"`
	IsVideoOff   bool   `json:"isVideoOff"`
	JoinedAt     int64  `json:"joinedAt"`
}

// ConnectCodeData stores temporary 6-digit user discovery codes
type ConnectCodeData struct {
	Code      string    `json:"code"`
	UserID    string    `json:"userId"`
	UserName  string    `json:"userName"`
	UserPhoto string    `json:"userPhoto"`
	CreatedAt time.Time `json:"createdAt"`
}
