package sites

import (
	"testing"
)

func TestFrameXTVExtractor_IsMatch(t *testing.T) {
	ext := NewFrameXTVExtractor()

	testCases := []struct {
		url      string
		expected bool
	}{
		{"https://framextv.cc/embed/movie/550", true},
		{"https://framextv.xyz/embed/tv/1399/1/1", true},
		{"https://api.framextv.xyz/api/stream?id=550", true},
		{"https://framextv.tech/embed/movie/123", true},
		{"framextv://movie/550", true},
		{"https://youtube.com/watch?v=123", false},
	}

	for _, tc := range testCases {
		res := ext.IsMatch(tc.url)
		if res != tc.expected {
			t.Errorf("IsMatch(%q) = %v; want %v", tc.url, res, tc.expected)
		}
	}
}
