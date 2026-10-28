package sites

import (
	"context"
	"testing"
	"time"
)

func TestAuntyMazaExtractor(t *testing.T) {
	extractor := NewAuntyMazaExtractor()

	testURLs := []string{
		"https://auntymaza.co.im/school-teen-babe-fucked-home-tution-teacher-tamil-homemade-porn/",
		"https://auntymaza.co.im/indian-girl-hard-doggy-fucking-young-in-lover-indian-sex/",
	}

	for _, u := range testURLs {
		if !extractor.IsMatch(u) {
			t.Fatalf("Expected IsMatch(%s) to be true", u)
		}

		ctx, cancel := context.WithTimeout(context.Background(), 20*time.Second)
		res, err := extractor.Extract(ctx, u)
		cancel()

		if err != nil {
			t.Logf("Extraction failed for %s: %v (skipping if network blocked)", u, err)
			continue
		}

		if !res.Success {
			t.Fatalf("Expected success=true for %s", u)
		}
		if res.PlayableURL == "" {
			t.Fatalf("Expected non-empty PlayableURL for %s", u)
		}
		t.Logf("Extracted successfully: Title=%s, Stream=%s, Thumb=%s", res.Title, res.PlayableURL, res.ThumbnailURL)
	}
}

func TestAuntyMazaUnpack(t *testing.T) {
	extractor := NewAuntyMazaExtractor()
	packed := `eval(function(p,a,c,k,e,d){while(c--)if(k[c])p=p.replace(new RegExp('\\b'+c.toString(a)+'\\b','g'),k[c]);return p}('2 1="0://3/4.5";',6,6,'https|stream|var|cdn.org|video|m3u8'.split('|')))`
	unpacked := extractor.unpackDeanEdwards(packed)
	expected := `var stream="https://cdn.org/video.m3u8";`
	if unpacked != expected {
		t.Fatalf("Unpack mismatch: got %q, want %q", unpacked, expected)
	}
}
