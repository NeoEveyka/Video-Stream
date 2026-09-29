package models

// ExtractRequest represents the incoming extraction payload
type ExtractRequest struct {
	URL     string `json:"url"`
	Refresh bool   `json:"refresh,omitempty"`
}

// ExtractResponse represents the standardized extraction output
type ExtractResponse struct {
	Success      bool              `json:"success"`
	OriginalURL  string            `json:"original_url"`
	PlayableURL  string            `json:"playable_url,omitempty"`
	Format       string            `json:"format,omitempty"` // mp4, m3u8, webm, etc.
	Title        string            `json:"title,omitempty"`
	ThumbnailURL string            `json:"thumbnail_url,omitempty"`
	Category     string            `json:"category,omitempty"`
	Duration     string            `json:"duration,omitempty"`
	Qualities    map[string]string `json:"qualities,omitempty"`
	Headers      map[string]string `json:"headers,omitempty"` // Dynamic HTTP headers needed for playback (Referer, Origin, Cookie, User-Agent)
	NeedsProxy   bool              `json:"needs_proxy,omitempty"`
	Message      string            `json:"message,omitempty"`
	Error        string            `json:"error,omitempty"`
}
