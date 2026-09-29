package sites

import (
	"context"
	"crypto/aes"
	"crypto/cipher"
	"encoding/hex"
	"encoding/json"
	"fmt"
	"net/url"
	"regexp"
	"strings"
	"url-video-stream-server/internal/httpx"
	"url-video-stream-server/internal/models"
)

var (
	// Precompiled Hubstream regexes
	hsVideoIdRe = regexp.MustCompile(`(?:/|id=)([a-zA-Z0-9_-]{4,20})`)
	hsAesKey    = []byte("kiemtienmua911ca")
	hsAesIv     = []byte("1234567890oiuytr")
)

type HubstreamExtractor struct{}

func NewHubstreamExtractor() *HubstreamExtractor {
	return &HubstreamExtractor{}
}

func (e *HubstreamExtractor) Name() string {
	return "hubstream"
}

func (e *HubstreamExtractor) Domains() []string {
	return []string{"hubstream.art", "hubstream", "molop.art"}
}

func (e *HubstreamExtractor) IsMatch(rawURL string) bool {
	lower := strings.ToLower(rawURL)
	return strings.Contains(lower, "hubstream.art") ||
		strings.Contains(lower, "hubstream") ||
		strings.Contains(lower, "molop.art")
}

func (e *HubstreamExtractor) Extract(ctx context.Context, rawURL string) (*models.ExtractResponse, error) {
	cleanURL := strings.TrimSpace(rawURL)
	var videoID string

	if strings.Contains(cleanURL, "#") {
		parts := strings.Split(cleanURL, "#")
		if len(parts) > 1 {
			hashPart := parts[1]
			if idx := strings.Index(hashPart, "&"); idx != -1 {
				hashPart = hashPart[:idx]
			}
			videoID = strings.TrimSpace(hashPart)
		}
	}

	if videoID == "" {
		matches := hsVideoIdRe.FindStringSubmatch(cleanURL)
		if len(matches) > 1 {
			videoID = matches[1]
		}
	}

	if videoID == "" {
		return nil, fmt.Errorf("could not extract Hubstream video ID from URL: %s", rawURL)
	}

	baseURL := "https://hubstream.art"
	if parsed, err := url.Parse(cleanURL); err == nil && parsed.Host != "" {
		baseURL = fmt.Sprintf("%s://%s", parsed.Scheme, parsed.Host)
	}

	apiURL := fmt.Sprintf("%s/api/v1/video?id=%s", baseURL, videoID)
	headers := map[string]string{
		"Referer": fmt.Sprintf("%s/#%s", baseURL, videoID),
		"Origin":  baseURL,
		"Accept":  "*/*",
	}

	bodyBytes, code, err := httpx.DefaultClient.FastGet(ctx, apiURL, headers, 64*1024)
	if err != nil || code != 200 {
		return nil, fmt.Errorf("hubstream API error: %v (code: %d)", err, code)
	}

	hexData := strings.TrimSpace(string(bodyBytes))
	ciphertext, err := hex.DecodeString(hexData)
	if err != nil {
		return nil, fmt.Errorf("failed decoding hubstream hex payload: %w", err)
	}

	if len(ciphertext) == 0 || len(ciphertext)%aes.BlockSize != 0 {
		return nil, fmt.Errorf("invalid ciphertext length from hubstream: %d", len(ciphertext))
	}

	block, err := aes.NewCipher(hsAesKey)
	if err != nil {
		return nil, fmt.Errorf("failed initializing AES cipher: %w", err)
	}

	mode := cipher.NewCBCDecrypter(block, hsAesIv)
	mode.CryptBlocks(ciphertext, ciphertext)

	// PKCS7 unpad
	length := len(ciphertext)
	if length > 0 {
		unpadding := int(ciphertext[length-1])
		if unpadding > 0 && unpadding <= aes.BlockSize && unpadding <= length {
			ciphertext = ciphertext[:(length - unpadding)]
		}
	}

	var data map[string]interface{}
	if err := json.Unmarshal(ciphertext, &data); err != nil {
		return nil, fmt.Errorf("failed parsing decrypted hubstream JSON: %w", err)
	}

	title := "Hubstream Video"
	if t, ok := data["title"].(string); ok && strings.TrimSpace(t) != "" {
		title = strings.TrimSpace(t)
	}

	var streamURL string
	if cfNative, ok := data["cfNative"].(string); ok && strings.TrimSpace(cfNative) != "" {
		streamURL = strings.TrimSpace(cfNative)
	} else if src, ok := data["source"].(string); ok && strings.TrimSpace(src) != "" {
		streamURL = strings.TrimSpace(src)
	}

	if streamURL == "" {
		return nil, fmt.Errorf("no playable stream URL found in hubstream response")
	}

	var thumbURL string
	if poster, ok := data["poster"].(string); ok && strings.TrimSpace(poster) != "" {
		poster = strings.TrimSpace(poster)
		if strings.HasPrefix(poster, "/") {
			thumbURL = baseURL + poster
		} else {
			thumbURL = poster
		}
	} else if thumb, ok := data["thumbnail"].(string); ok && strings.TrimSpace(thumb) != "" {
		thumb = strings.TrimSpace(thumb)
		if strings.HasPrefix(thumb, "/") {
			thumbURL = baseURL + thumb
		} else {
			thumbURL = thumb
		}
	}

	return &models.ExtractResponse{
		Success:      true,
		OriginalURL:  rawURL,
		PlayableURL:  streamURL,
		Format:       "m3u8",
		Title:        title,
		ThumbnailURL: thumbURL,
		Category:     "Entertainment",
		Headers: map[string]string{
			"Referer": baseURL + "/",
			"Origin":  baseURL,
		},
		Message: "Hubstream HLS stream extracted in hyper-speed 🚀",
	}, nil
}
