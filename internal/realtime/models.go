package realtime

import (
	"encoding/json"
	"time"
)

// Event types sent over WebSocket
const (
	// Chat events
	EventChatMessage          = "chat_message"
	EventMessageSent          = "message_sent"
	EventMessageDelivered    = "message_delivered"
	EventMessageRead         = "message_read"
	EventOfflineDelivered    = "offline_messages_delivered"
	EventDeleteMessage       = "delete_message"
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
	EventPartyQueryActive    = "party_query_active"
	EventPartyActiveList     = "party_active_list"
	EventPartyCreated        = "party_created"
	EventPartyEnded          = "party_ended"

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
	ID             string                 `json:"id"`
	ChatID         string                 `json:"chatId"`
	SenderID       string                 `json:"senderId"`
	SenderName     string                 `json:"senderName"`
	SenderPhoto    string                 `json:"senderPhoto,omitempty"`
	RecipientID    string                 `json:"recipientId"`
	EncryptedText  string                 `json:"encryptedText"` // E2EE encrypted ciphertext
	Type           string                 `json:"type"`          // text, image, video, audio, file
	MediaURL       string                 `json:"mediaUrl,omitempty"`
	ThumbnailURL   string                 `json:"thumbnailUrl,omitempty"`
	FileName       string                 `json:"fileName,omitempty"`
	FileSize       int64                  `json:"fileSize,omitempty"`
	DurationMs     int                    `json:"durationMs,omitempty"`
	ReplyToID      string                 `json:"replyToId,omitempty"`
	CreatedAt      int64                  `json:"createdAt"`
	ExtraData      map[string]interface{} `json:"extraData,omitempty"`
}

// FromMap populates ChatMessagePayload directly from a map with zero JSON serialization overhead
func (p *ChatMessagePayload) FromMap(raw map[string]interface{}) error {
	getString := func(keys ...string) string {
		for _, k := range keys {
			if v, ok := raw[k]; ok && v != nil {
				if s, ok := v.(string); ok && s != "" {
					return s
				}
			}
		}
		return ""
	}

	getInt64 := func(keys ...string) int64 {
		for _, k := range keys {
			if v, ok := raw[k]; ok && v != nil {
				switch n := v.(type) {
				case float64:
					return int64(n)
				case int64:
					return n
				case int:
					return int64(n)
				case string:
					if t, err := time.Parse(time.RFC3339, n); err == nil {
						return t.UnixMilli()
					}
				}
			}
		}
		return 0
	}

	p.ID = getString("id", "messageId", "docId")
	p.ChatID = getString("chatId", "chat_id", "connectionId", "connection_id")
	p.SenderID = getString("senderId", "sender_id", "userId")
	p.SenderName = getString("senderName", "sender_name")
	p.SenderPhoto = getString("senderPhoto", "sender_photo")
	p.RecipientID = getString("recipientId", "recipient_id", "receiverId", "receiver_id", "targetId")
	p.EncryptedText = getString("encryptedText", "encrypted_text", "text", "content", "message", "body")
	p.Type = getString("type", "messageType")
	if p.Type == "" {
		p.Type = "text"
	}
	p.MediaURL = getString("mediaUrl", "media_url")
	p.ThumbnailURL = getString("thumbnailUrl", "thumbnail_url")
	p.FileName = getString("fileName", "file_name")
	p.ReplyToID = getString("replyToId", "reply_to_id", "replyToMessageId")
	p.CreatedAt = getInt64("createdAt", "created_at", "timestamp", "sentAt", "sent_at")
	if p.CreatedAt == 0 {
		p.CreatedAt = time.Now().UnixMilli()
	}

	if fs, ok := raw["fileSize"].(float64); ok {
		p.FileSize = int64(fs)
	} else if fs, ok := raw["fileSizeBytes"].(float64); ok {
		p.FileSize = int64(fs)
	}

	if d, ok := raw["durationMs"].(float64); ok {
		p.DurationMs = int(d)
	} else if d, ok := raw["mediaDurationSeconds"].(float64); ok {
		p.DurationMs = int(d * 1000)
	}

	if ed, ok := raw["extraData"].(map[string]interface{}); ok {
		p.ExtraData = ed
	} else if ed, ok := raw["extra_data"].(map[string]interface{}); ok {
		p.ExtraData = ed
	}

	return nil
}

// UnmarshalJSON custom unmarshaler supporting both Flutter and Go client formats
func (p *ChatMessagePayload) UnmarshalJSON(data []byte) error {
	var raw map[string]interface{}
	if err := json.Unmarshal(data, &raw); err != nil {
		return err
	}
	return p.FromMap(raw)
}

// MarshalJSON provides both Dart-friendly and Go-friendly keys so no client fails
func (p *ChatMessagePayload) MarshalJSON() ([]byte, error) {
	type Alias ChatMessagePayload
	return json.Marshal(&struct {
		*Alias
		Text       string                 `json:"text"`
		ReceiverID string                 `json:"receiverId"`
		Timestamp  int64                  `json:"timestamp"`
		ExtraData  map[string]interface{} `json:"extraData,omitempty"`
	}{
		Alias:      (*Alias)(p),
		Text:       p.EncryptedText,
		ReceiverID: p.RecipientID,
		Timestamp:  p.CreatedAt,
		ExtraData:  p.ExtraData,
	})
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

// PartyRoomSummary represents structured public metadata for an active party room
type PartyRoomSummary struct {
	RoomID              string  `json:"roomId"`
	RoomCode            string  `json:"roomCode"`
	HostID              string  `json:"hostId"`
	HostName            string  `json:"hostName"`
	HostPhoto           string  `json:"hostPhoto"`
	ParticipantCount    int     `json:"participantCount"`
	Status              string  `json:"status"` // 'active', 'ended'
	VideoTitle          string  `json:"videoTitle"`
	OriginalURL         string  `json:"originalUrl"`
	PlayableURL         string  `json:"playableUrl"`
	VideoType           string  `json:"videoType"`
	VideoCategory       string  `json:"videoCategory"`
	VideoThumbnail      string  `json:"videoThumbnail"`
	VideoDuration       string  `json:"videoDuration"`
	VideoDescription    string  `json:"videoDescription"`
	IsPlaying           bool    `json:"isPlaying"`
	CurrentPosSeconds   float64 `json:"currentPositionSeconds"`
	CreatedAt           int64   `json:"createdAt"`
	IsPrivate           bool    `json:"isPrivate"`
	HasPassword         bool    `json:"hasPassword"`
	MaxParticipants     int     `json:"maxParticipants"`
	AllowChat           bool    `json:"allowChat"`
	AllowReactions      bool    `json:"allowReactions"`
	OnlyHostCanControl  bool    `json:"onlyHostCanControl"`
}
