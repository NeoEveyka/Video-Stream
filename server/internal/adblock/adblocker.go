package adblock

import (
	"regexp"
	"strings"
)

// List of known video ad networks, trackers, popunder domains, and adult ad providers
var adDomainKeywords = []string{
	"trafficjunky",
	"tjassets",
	"exoclick",
	"exosrv",
	"tsyndicate",
	"juicyads",
	"popads",
	"propellerads",
	"adsterra",
	"doubleclick",
	"googleads",
	"pagead2",
	"ero-advertising",
	"realsrv",
	"adx.",
	"adservice",
	"adserver",
	"delivery.ad",
	"spotxchange",
	"aniview",
	"tubecup",
	"stripchat.com/api/v",
	"bongacams.com/promo",
	"chaturbate.com/affiliates",
	"livejasmin.com/track",
	"clickadu",
	"hilltopads",
	"trafficstars",
	"adtng",
	"adform",
	"cpmstar",
	"smartadserver",
	"openx.net",
	"rubiconproject",
	"pubmatic",
	"casalemedia",
	"adnxs.com",
}

// URL path patterns indicating ad media or tracking requests
var adPathPatterns = []string{
	"/ads/",
	"/ad/",
	"/preroll",
	"/midroll",
	"/postroll",
	"/ad_break",
	"adunit",
	"vast.xml",
	"vmap.xml",
	"advertisement",
	"commercial",
	"delivery/impressions",
	"/ad-tag",
	"tracking.php",
}

// IsAdURL checks if a target URL matches known ad domains or ad media patterns
func IsAdURL(rawURL string) bool {
	lower := strings.ToLower(rawURL)

	for _, kw := range adDomainKeywords {
		if strings.Contains(lower, kw) {
			return true
		}
	}

	for _, pattern := range adPathPatterns {
		if strings.Contains(lower, pattern) {
			return true
		}
	}

	return false
}

var (
	cueOutRe        = regexp.MustCompile(`^#EXT-X-CUE-(?:OUT|IN)`)
	discontinuityRe = regexp.MustCompile(`^#EXT-X-DISCONTINUITY`)
)

// FilterM3U8 sanitizes HLS manifests by stripping ad tags and ad segments
func FilterM3U8(content string) string {
	lines := strings.Split(content, "\n")
	var cleaned []string
	skipNextSegment := false

	for _, line := range lines {
		trimmed := strings.TrimSpace(line)

		// 1. Strip SCTE-35 ad break cue tags
		if cueOutRe.MatchString(trimmed) {
			skipNextSegment = strings.Contains(trimmed, "CUE-OUT")
			continue
		}

		// 2. Strip ad discontinuity tags
		if discontinuityRe.MatchString(trimmed) {
			continue
		}

		// 3. Strip ad segments
		if strings.HasPrefix(trimmed, "#EXTINF:") {
			if skipNextSegment {
				skipNextSegment = false
				continue
			}
		}

		// 4. Check if the segment URI points to an ad server
		if !strings.HasPrefix(trimmed, "#") && trimmed != "" {
			if IsAdURL(trimmed) {
				// Remove preceding #EXTINF if possible from cleaned
				if len(cleaned) > 0 && strings.HasPrefix(cleaned[len(cleaned)-1], "#EXTINF:") {
					cleaned = cleaned[:len(cleaned)-1]
				}
				continue
			}
		}

		cleaned = append(cleaned, line)
	}

	return strings.Join(cleaned, "\n")
}
