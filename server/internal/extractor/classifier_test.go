package extractor

import (
	"testing"
)

func TestClassifier(t *testing.T) {
	tests := []struct {
		url      string
		title    string
		expected string
	}{
		// 18+ / Adult tests
		{
			url:      "https://www.pornhub.com/view_video.php?viewkey=ph123",
			title:    "Hot Video",
			expected: "18+ / Adult",
		},
		{
			url:      "https://xvideos.com/video123",
			title:    "Sample",
			expected: "18+ / Adult",
		},
		{
			url:      "https://example.com/video.mp4",
			title:    "Desi Bhabhi Romance MMS Leaked Scene",
			expected: "18+ / Adult",
		},
		{
			url:      "https://ullu.app/stream/123",
			title:    "Charmsukh Episode 1",
			expected: "18+ / Adult",
		},
		{
			url:      "https://example.com/clip.mp4",
			title:    "18+ Uncut Sexy Scene",
			expected: "18+ / Adult",
		},

		// Shorts / Reels
		{
			url:      "https://www.youtube.com/shorts/abc12345",
			title:    "Crazy trick shot #shorts",
			expected: "Shorts / Reels",
		},
		{
			url:      "https://www.instagram.com/reel/C3abc123/",
			title:    "Dancing in rain",
			expected: "Shorts / Reels",
		},

		// Music
		{
			url:      "https://www.youtube.com/watch?v=music123",
			title:    "Arijit Singh - Kesariya Official Audio Song",
			expected: "Music",
		},
		{
			url:      "https://open.spotify.com/track/12345",
			title:    "Lofi Chill Beats",
			expected: "Music",
		},

		// Trailers
		{
			url:      "https://youtube.com/watch?v=trl123",
			title:    "Deadpool & Wolverine Official Trailer HD",
			expected: "Trailers",
		},

		// TV Series
		{
			url:      "https://netflix.com/watch/123",
			title:    "Stranger Things Season 4 Episode 1",
			expected: "TV Series",
		},

		// Anime
		{
			url:      "https://crunchyroll.com/series/naruto",
			title:    "Jujutsu Kaisen Episode 5 Eng Sub",
			expected: "Anime",
		},

		// Educational
		{
			url:      "https://youtube.com/watch?v=edu123",
			title:    "Flutter & Dart Full Course Tutorial for Beginners",
			expected: "Educational",
		},

		// Gaming
		{
			url:      "https://twitch.tv/streamer",
			title:    "GTA 5 Roleplay Gameplay Live Stream",
			expected: "Gaming",
		},

		// Sports
		{
			url:      "https://cricbuzz.com/match",
			title:    "India vs Pakistan T20 World Cup Match Highlights",
			expected: "Sports",
		},

		// Default fallback
		{
			url:      "https://example.com/random-page",
			title:    "Random Video Content",
			expected: "General",
		},
	}

	for _, tt := range tests {
		got := Classify(tt.url, tt.title)
		if got != tt.expected {
			t.Errorf("Classify(%q, %q) = %q; want %q", tt.url, tt.title, got, tt.expected)
		}
	}
}
