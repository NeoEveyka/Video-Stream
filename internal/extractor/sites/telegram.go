package sites

import (
	"context"
	"encoding/json"
	"fmt"
	"net/url"
	"strings"
	"url-video-stream-server/internal/httpx"
	"url-video-stream-server/internal/models"
)

type TelegramExtractor struct {
	pythonBaseURL string
}

func NewTelegramExtractor(pythonBaseURL string) *TelegramExtractor {
	if pythonBaseURL == "" {
		pythonBaseURL = "http://127.0.0.1:8000"
	}
	return &TelegramExtractor{
		pythonBaseURL: strings.TrimRight(pythonBaseURL, "/"),
	}
}

func (e *TelegramExtractor) Name() string {
	return "telegram"
}

func (e *TelegramExtractor) Domains() []string {
	return []string{"t.me", "telegram.me", "telegram.dog", "web.telegram.org"}
}

func (e *TelegramExtractor) IsMatch(rawURL string) bool {
	lower := strings.ToLower(rawURL)
	return strings.Contains(lower, "t.me/") ||
		strings.Contains(lower, "telegram.me/") ||
		strings.Contains(lower, "telegram.dog/") ||
		strings.Contains(lower, "web.telegram.org/") ||
		strings.HasPrefix(lower, "tg://")
}

func (e *TelegramExtractor) Extract(ctx context.Context, rawURL string) (*models.ExtractResponse, error) {
	reqURL := fmt.Sprintf("%s/extract?url=%s", e.pythonBaseURL, url.QueryEscape(rawURL))
	bodyBytes, code, err := httpx.DefaultClient.FastGet(ctx, reqURL, nil, 64*1024)
	if err != nil || code != 200 {
		return nil, fmt.Errorf("telegram engine unreachable or returned error: %v (code: %d)", err, code)
	}

	var tgData struct {
		Success       bool    `json:"success"`
		Title         string  `json:"title"`
		OriginalTitle string  `json:"originalTitle"`
		FileSize      int64   `json:"fileSize"`
		FileSizeMb    float64 `json:"fileSizeMb"`
		MimeType      string  `json:"mimeType"`
		Duration      int     `json:"duration"`
		ThumbnailURL  string  `json:"thumbnailUrl"`
		StreamURL     string  `json:"streamUrl"`
		DownloadURL   string  `json:"downloadUrl"`
		MessageID     int     `json:"messageId"`
		Chat          string  `json:"chat"`
	}

	if err := json.Unmarshal(bodyBytes, &tgData); err != nil {
		return nil, fmt.Errorf("failed to parse telegram response: %w", err)
	}

	// Convert stream and thumb paths to relative URLs (e.g. /stream/... and /thumb/...)
	// so extract_handler can prepend the public host (Render / Go Server URL).
	streamPath := strings.TrimSpace(tgData.StreamURL)
	if streamPath != "" {
		if parsed, err := url.Parse(streamPath); err == nil && parsed.Path != "" {
			streamPath = parsed.RequestURI()
		} else if !strings.HasPrefix(streamPath, "/") {
			streamPath = "/" + streamPath
		}
	}

	thumbPath := strings.TrimSpace(tgData.ThumbnailURL)
	if thumbPath != "" {
		if parsed, err := url.Parse(thumbPath); err == nil && parsed.Path != "" {
			thumbPath = parsed.RequestURI()
		} else if !strings.HasPrefix(thumbPath, "/") {
			thumbPath = "/" + thumbPath
		}
	}

	format := "mp4"
	if strings.Contains(tgData.MimeType, "matroska") || strings.Contains(tgData.MimeType, "mkv") {
		format = "mkv"
	} else if strings.Contains(tgData.MimeType, "webm") {
		format = "webm"
	}

	durationStr := ""
	if tgData.Duration > 0 {
		mins := tgData.Duration / 60
		secs := tgData.Duration % 60
		durationStr = fmt.Sprintf("%02d:%02d", mins, secs)
	}

	return &models.ExtractResponse{
		Success:      true,
		OriginalURL:  rawURL,
		PlayableURL:  streamPath,
		Format:       format,
		Title:        tgData.Title,
		ThumbnailURL: thumbPath,
		Category:     "Telegram",
		Duration:     durationStr,
		NeedsProxy:   false,
		Message:      "Extracted via Telegram High-Speed Stream Engine 🚀",
	}, nil
}
