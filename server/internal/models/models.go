package models

// ExtractRequest represents the incoming extraction payload
type ExtractRequest struct {
	URL     string `json:"url"`
	Refresh bool   `json:"refresh,omitempty"`
}

// SubtitleTrack represents a subtitle track in WebVTT / SRT format
type SubtitleTrack struct {
	Language string `json:"language"`
	URL      string `json:"url"`
	Format   string `json:"format,omitempty"` // vtt, srt, ass
	Label    string `json:"label,omitempty"`
}

// VegaEpisode represents a structured television or web-series episode
type VegaEpisode struct {
	SeasonNumber  string `json:"season_number"`
	EpisodeNumber string `json:"episode_number"`
	Title         string `json:"title"`
	FileToken     string `json:"file_token"`
	PlayableURL   string `json:"playable_url,omitempty"`
}

// VegaSeason represents a television or web-series season with its episodes
type VegaSeason struct {
	SeasonNumber string        `json:"season_number"`
	Title        string        `json:"title"`
	Episodes     []VegaEpisode `json:"episodes"`
}

// AudioTrack represents an alternate audio track (e.g. Hindi, English, Tamil)
type AudioTrack struct {
	Label    string `json:"label"`
	Language string `json:"language"`
	URL      string `json:"url"`
	TrackID  string `json:"track_id,omitempty"`
	Default  bool   `json:"default,omitempty"`
}

// ExtractResponse represents the standardized extraction output
type ExtractResponse struct {
	Success        bool              `json:"success"`
	OriginalURL    string            `json:"original_url"`
	PlayableURL    string            `json:"playable_url,omitempty"`
	Format         string            `json:"format,omitempty"` // mp4, m3u8, webm, etc.
	Title          string            `json:"title,omitempty"`
	ThumbnailURL   string            `json:"thumbnail_url,omitempty"`
	Category       string            `json:"category,omitempty"`
	Duration       string            `json:"duration,omitempty"`
	Qualities      map[string]string `json:"qualities,omitempty"`
	AudioTracks    []AudioTrack      `json:"audio_tracks,omitempty"`
	Subtitles      map[string]string `json:"subtitles,omitempty"` // Map of language/label -> URL (vtt/srt)
	SubtitleTracks []SubtitleTrack   `json:"subtitle_tracks,omitempty"`
	Headers        map[string]string `json:"headers,omitempty"` // Dynamic HTTP headers needed for playback (Referer, Origin, Cookie, User-Agent)
	NeedsProxy     bool              `json:"needs_proxy,omitempty"`
	Message        string            `json:"message,omitempty"`
	Error          string            `json:"error,omitempty"`
	Seasons        []VegaSeason      `json:"seasons,omitempty"`
}

