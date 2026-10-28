package extractor

import (
	"net/url"
	"regexp"
	"strings"
)

// Classifier performs deep heuristic and semantic category detection
type Classifier struct{}

var (
	// Comprehensive Adult Domains
	adultDomains = []string{
		"pornhub", "xvideos", "xnxx", "xhamster", "spankbang", "redtube", "youporn", "tube8", "xtube",
		"eporner", "beeg", "tnaflix", "drtuber", "txxx", "hclips", "faphouse", "onlyfans", "fansly",
		"stripchat", "chaturbate", "camsoda", "bongacams", "livejasmin", "myfreecams", "flirt4free", "cam4",
		"brazzers", "bangbros", "naughtyamerica", "realitykings", "mofos", "evilangel", "wicked", "digitalplayground",
		"twistys", "babes", "fakehub", "teamskeet", "nubiles", "kink.com", "lustcinema", "ullu", "kooku",
		"primeplay", "besharams", "hotshots", "rabbitmovies", "huntersapp", "cliffmovies", "hotmanga",
		"nhentai", "hentaihaven", "hanime", "rule34", "hqporner", "xvideos2", "xhamster2", "vidos", "sexvid",
		"erome", "cyberdrop", "coomer", "kemono", "fapello", "heavy-r", "motherless", "javhd", "javlibrary",
		"javsub", "missav", "jable", "supjav", "javmost", "daftsex", "youjizz", "slutload", "empflix",
		"4tube", "pornone", "pussyspace", "xfantasy", "xmovies", "desiuncut", "desitales", "fapnado",
		"kamareels", "youx", "kamababa", "indiansexstories", "bhabhixxx", "desisex", "hotsex", "xhamsterlive",
		"streamporn", "porn555", "tubegalore", "pornhat", "gotporn", "upornia", "hotpic", "kiwi99", "kiwi100",
		"desi49", "pvtcdn", "auntymaza", "luluvido", "luluvdo", "lulustream",
	}

	// Adult Keywords & Transliterated Hindi/Desi terms
	adultKeywords = []string{
		"18+", "18 +", "18plus", "18-plus", "adult", "nsfw", "xxx", "porn", "porno", "sex",
		"sexy", "erotic", "erotica", "nude", "nudity", "nudes", "naked", "uncensored", "leaked",
		"leak", "mms", "scandal", "boobs", "tits", "pussy", "dick", "cock", "blowjob", "anal",
		"creampie", "hardcore", "softcore", "milf", "hentai", "ecchi", "camwhores", "stripper",
		"striptease", "twerk", "sensual", "horny", "lust", "swinger", "voyeur", "fetish", "bdsm",
		"playboy", "penthouse", "dirty", "naughty", "adults only", "for adults", "bhabhi", "aunty",
		"chudai", "suhagraat", "desi sex", "hot bhabhi", "sexy bhabhi", "desi porn", "desi mms",
		"leaked mms", "ullu original", "kooku app", "primeplay", "hot video", "hot reel", "hot photo",
		"hot scene", "bed scene", "bold scene", "lip lock", "smooch", "kissing scene", "intimate scene",
		"exposed", "hot romance 18+", "18+ web series", "adult scene", "sensual dance",
	}

	// Shorts / Reels domains & patterns
	shortsDomains = []string{
		"tiktok.com", "pin.it", "pinterest.com", "snapchat.com", "kwai", "likee", "moj", "josh", "sharechat",
	}

	// Music Keywords & Domains
	musicDomains = []string{
		"spotify.com", "soundcloud.com", "gaana.com", "jiosaavn.com", "wynk.in", "audiomack.com", "bandcamp.com", "mixcloud.com",
	}
	musicKeywords = []string{
		"song", "songs", "music", "audio", "mp3", "soundtrack", "ost", "lyrics", "lyrical", "remix",
		"dj remix", "lofi", "slowed reverb", "slowed + reverb", "bass boosted", "acoustic", "unplugged",
		"album audio", "live concert", "orchestra", "instrumental", "cover song", "gaana", "geet", "t-series",
		"speed records", "vevo", "zee music", "official track", "music video", "singer",
	}

	// Trailer Keywords
	trailerKeywords = []string{
		"official trailer", "trailer", "teaser", "official teaser", "first look", "motion poster",
		"sneak peek", "launch promo", "announcement trailer", "trailer launch", "final trailer",
	}

	// Anime Keywords & Domains
	animeDomains = []string{
		"crunchyroll.com", "funimation.com", "gogoanime", "9anime", "zoro.to", "aniwatch", "animepahe", "myanimelist.net",
	}
	animeKeywords = []string{
		"anime", "manga", "otaku", "naruto", "one piece", "dragon ball", "attack on titan", "demon slayer",
		"jujutsu kaisen", "bleach", "death note", "my hero academia", "chainsaw man", "tokyo ghoul",
		"hunter x hunter", "solo leveling", "boruto", "anime episode", "anime eng sub", "anime hindi dub", "ova", "amv",
	}

	// TV Series Keywords & Patterns
	seriesRegex    = regexp.MustCompile(`(?i)\b(s\d{1,2}\s*e\d{1,2}|season\s*\d+|episode\s*\d+|ep\s*\d+|web\s*series|tv\s*series|k-drama|kdrama|c-drama|serial|full\s*episode)\b`)
	seriesKeywords = []string{
		"season 1", "season 2", "season 3", "season 4", "season 5",
		"episode 1", "episode 2", "episode 3", "episode 4", "episode 5",
		"web series", "tv series", "tv show", "k-drama", "kdrama", "c-drama", "serial", "full episode",
	}

	// Movie Keywords
	movieKeywords = []string{
		"full movie", "hd movie", "hindi movie", "bollywood movie", "hollywood movie", "south movie",
		"tamil movie", "telugu movie", "punjabi movie", "hindi dubbed movie", "720p bluray", "1080p web-dl",
		"4k uhd movie", "box office", "blockbuster film", "feature film", "cinema hall", "mkvfun", "full hd movie",
	}

	// Gaming Keywords & Domains
	gamingDomains = []string{
		"twitch.tv", "steamcommunity.com", "steampowered.com", "roblox.com", "ign.com", "gamespot.com", "epicgames.com",
	}
	gamingKeywords = []string{
		"gameplay", "walkthrough", "lets play", "gaming", "gamer", "game stream", "esports", "speedrun",
		"gta 5", "gta v", "gta 6", "pubg", "bgmi", "free fire", "minecraft", "roblox", "valorant",
		"csgo", "cs2", "counter strike", "fortnite", "call of duty", "warzone", "apex legends", "god of war",
		"elden ring", "cyberpunk", "playstation", "ps5", "xbox", "nintendo switch",
	}

	// Sports Keywords & Domains
	sportsDomains = []string{
		"espn.com", "cricbuzz.com", "espncricinfo.com", "nba.com", "fifa.com", "uefa.com", "wwe.com", "formula1.com",
	}
	sportsKeywords = []string{
		"match highlights", "full match", "cricket match", "ipl 202", "world cup", "t20", "test match",
		"wicket", "sixes", "century", "football match", "goal", "premier league", "champions league",
		"la liga", "messi", "ronaldo", "virat kohli", "rohit sharma", "ms dhoni", "nba highlights",
		"wimbledon", "wwe raw", "wwe smackdown", "wrestling", "badminton", "olympics", "formula 1",
	}

	// News & Politics Keywords & Domains
	newsDomains = []string{
		"bbc.com", "cnn.com", "ndtv.com", "aajtak.in", "abplive.com", "indiatoday.in", "thehindu.com", "timesofindia", "reuters.com", "aljazeera.com",
	}
	newsKeywords = []string{
		"breaking news", "live news", "bulletin", "headline", "press conference", "parliament",
		"election results", "narendra modi", "bjp", "congress", "rahul gandhi", "white house",
		"president", "prime minister", "supreme court", "geopolitics", "war update", "budget 202",
	}

	// Educational Keywords & Domains
	educationalDomains = []string{
		"coursera.org", "udemy.com", "edx.org", "khanacademy.org", "unacademy.com", "byjus.com", "physicswallah", "geeksforgeeks", "w3schools", "leetcode",
	}
	educationalKeywords = []string{
		"lecture", "tutorial", "course", "learn in", "full course", "coding", "programming", "flutter",
		"python tutorial", "javascript", "react", "html css", "java", "data structures", "algorithms",
		"class 10", "class 12", "jee mains", "neet exam", "upsc preparation", "ssc cgl", "physics",
		"chemistry", "mathematics", "biology", "history lesson", "study tips",
	}

	// Science & Technology
	techDomains = []string{
		"techcrunch.com", "theverge.com", "wired.com", "gsmarena.com", "nasa.gov", "isro.gov.in",
	}
	techKeywords = []string{
		"tech review", "smartphone unboxing", "gadget review", "iphone", "samsung galaxy", "ai tool",
		"chatgpt", "artificial intelligence", "quantum computing", "robotics", "space exploration",
		"nasa", "isro rocket launch", "spacex", "gpu review", "nvidia rtx", "processor", "intel vs amd", "tech news",
	}

	// Comedy
	comedyKeywords = []string{
		"comedy", "funny", "standup comedy", "stand up", "roast", "meme compilation", "prank video",
		"comedy sketch", "jokes", "laughter", "hilarious", "funny moments", "carryminati", "bb ki vines",
		"ashish chanchlani", "harsh beniwal", "samay raina", "bassi", "zakir khan",
	}

	// Cooking & Food
	cookingKeywords = []string{
		"recipe", "cooking", "how to cook", "how to make", "street food", "food vlog", "food review",
		"food challenge", "biryani recipe", "paneer recipe", "cake recipe", "chef", "kitchen", "delicious",
		"tasty dish", "street food tour", "village cooking", "masterchef", "mukbang",
	}

	// Fitness & Health
	fitnessKeywords = []string{
		"workout", "gym workout", "fitness", "exercise", "bodybuilding", "weight loss", "fat loss",
		"muscle gain", "yoga", "pranayama", "diet plan", "protein", "biceps workout", "chest workout",
		"six pack", "calisthenics", "cardio", "health tips",
	}

	// Travel & Events
	travelKeywords = []string{
		"travel vlog", "travel guide", "places to visit", "top 10 places", "road trip", "solo travel",
		"tour guide", "hotel tour", "resort tour", "backpacking", "manali trip", "goa trip", "ladakh",
		"wanderlust", "festival celebration", "concert tour",
	}

	// Pets & Animals
	petsKeywords = []string{
		"dog", "puppy", "cat", "kitten", "cute animals", "funny animals", "pets", "wildlife", "safari",
		"lion", "tiger", "elephant", "animal rescue", "national geographic wild",
	}

	// Autos & Vehicles
	autosKeywords = []string{
		"car review", "bike review", "supercar", "hypercar", "test drive", "top speed test", "drag race",
		"exhaust sound", "mileage test", "modified car", "moto vlog", "motovlog", "bmw", "audi", "mercedes",
		"ferrari", "lamborghini", "toyota fortuner", "royal enfield", "ktm duke",
	}

	// Beauty & Fashion
	beautyKeywords = []string{
		"makeup tutorial", "skincare routine", "fashion haul", "outfit ideas", "haul video", "meesho haul",
		"myntra haul", "zara haul", "hair style", "haircut", "glow up", "grooming tips", "beauty hacks",
	}

	// Podcasts
	podcastKeywords = []string{
		"podcast", "podcast episode", "interview with", "exclusive interview", "talk show", "deep conversation",
		"beerbiceps", "joe rogan", "lex fridman", "unfiltered podcast",
	}

	// Vlogs
	vlogKeywords = []string{
		"vlog", "vlogs", "daily vlog", "family vlog", "lifestyle vlog", "day in my life", "morning routine",
		"routine", "spending 24 hours", "sourav joshi", "flying beast",
	}

	// Documentary
	documentaryKeywords = []string{
		"documentary", "docuseries", "investigative documentary", "real story of", "untold story", "biography",
		"history documentary", "discovery channel", "national geographic",
	}
)

// Classify performs deep analysis on URL, Title, and optional description/tags
func Classify(rawURL, title string) string {
	combined := strings.ToLower(strings.TrimSpace(rawURL + " " + title))
	urlLower := strings.ToLower(rawURL)
	titleLower := strings.ToLower(title)

	var host string
	if parsed, err := url.Parse(rawURL); err == nil {
		host = strings.ToLower(parsed.Host)
	}

	// ── 1. 18+ / Adult Deep Analysis (Highest Priority Safety Check) ──
	for _, domain := range adultDomains {
		if host != "" && (strings.Contains(host, domain) || strings.HasSuffix(host, "."+domain)) {
			return "18+ / Adult"
		}
		if strings.Contains(urlLower, domain) {
			return "18+ / Adult"
		}
	}

	for _, kw := range adultKeywords {
		if strings.Contains(combined, kw) {
			return "18+ / Adult"
		}
	}

	// ── 2. Shorts / Reels Detection ──
	if strings.Contains(urlLower, "/shorts/") ||
		strings.Contains(urlLower, "/reel/") ||
		strings.Contains(urlLower, "/reels/") ||
		strings.Contains(titleLower, "#shorts") ||
		strings.Contains(titleLower, "#reel") ||
		strings.Contains(titleLower, "#reels") {
		return "Shorts / Reels"
	}
	for _, domain := range shortsDomains {
		if strings.Contains(urlLower, domain) {
			return "Shorts / Reels"
		}
	}

	// ── 3. Trailers ──
	for _, kw := range trailerKeywords {
		if strings.Contains(titleLower, kw) || strings.Contains(urlLower, kw) {
			return "Trailers"
		}
	}

	// ── 4. Anime ──
	for _, domain := range animeDomains {
		if strings.Contains(urlLower, domain) {
			return "Anime"
		}
	}
	for _, kw := range animeKeywords {
		if strings.Contains(combined, kw) {
			return "Anime"
		}
	}

	// ── 5. Music ──
	for _, domain := range musicDomains {
		if strings.Contains(urlLower, domain) {
			return "Music"
		}
	}
	for _, kw := range musicKeywords {
		if strings.Contains(combined, kw) {
			return "Music"
		}
	}

	// ── 6. TV Series / Episodes ──
	if seriesRegex.MatchString(titleLower) {
		return "TV Series"
	}
	for _, kw := range seriesKeywords {
		if strings.Contains(combined, kw) {
			return "TV Series"
		}
	}

	// ── 7. Movies ──
	for _, kw := range movieKeywords {
		if strings.Contains(combined, kw) {
			return "Movies"
		}
	}

	// ── 8. Gaming ──
	for _, domain := range gamingDomains {
		if strings.Contains(urlLower, domain) {
			return "Gaming"
		}
	}
	for _, kw := range gamingKeywords {
		if strings.Contains(combined, kw) {
			return "Gaming"
		}
	}

	// ── 9. Sports ──
	for _, domain := range sportsDomains {
		if strings.Contains(urlLower, domain) {
			return "Sports"
		}
	}
	for _, kw := range sportsKeywords {
		if strings.Contains(combined, kw) {
			return "Sports"
		}
	}

	// ── 10. News & Politics ──
	for _, domain := range newsDomains {
		if strings.Contains(urlLower, domain) {
			return "News & Politics"
		}
	}
	for _, kw := range newsKeywords {
		if strings.Contains(combined, kw) {
			return "News & Politics"
		}
	}

	// ── 11. Podcasts ──
	for _, kw := range podcastKeywords {
		if strings.Contains(combined, kw) {
			return "Podcasts"
		}
	}

	// ── 12. Educational ──
	for _, domain := range educationalDomains {
		if strings.Contains(urlLower, domain) {
			return "Educational"
		}
	}
	for _, kw := range educationalKeywords {
		if strings.Contains(combined, kw) {
			return "Educational"
		}
	}

	// ── 13. Science & Technology ──
	for _, domain := range techDomains {
		if strings.Contains(urlLower, domain) {
			return "Science & Technology"
		}
	}
	for _, kw := range techKeywords {
		if strings.Contains(combined, kw) {
			return "Science & Technology"
		}
	}

	// ── 14. Comedy ──
	for _, kw := range comedyKeywords {
		if strings.Contains(combined, kw) {
			return "Comedy"
		}
	}

	// ── 15. Cooking & Food ──
	for _, kw := range cookingKeywords {
		if strings.Contains(combined, kw) {
			return "Cooking & Food"
		}
	}

	// ── 16. Fitness & Health ──
	for _, kw := range fitnessKeywords {
		if strings.Contains(combined, kw) {
			return "Fitness & Health"
		}
	}

	// ── 17. Autos & Vehicles ──
	for _, kw := range autosKeywords {
		if strings.Contains(combined, kw) {
			return "Autos & Vehicles"
		}
	}

	// ── 18. Beauty & Fashion ──
	for _, kw := range beautyKeywords {
		if strings.Contains(combined, kw) {
			return "Beauty & Fashion"
		}
	}

	// ── 19. Travel & Events ──
	for _, kw := range travelKeywords {
		if strings.Contains(combined, kw) {
			return "Travel & Events"
		}
	}

	// ── 20. Pets & Animals ──
	for _, kw := range petsKeywords {
		if strings.Contains(combined, kw) {
			return "Pets & Animals"
		}
	}

	// ── 21. Vlogs ──
	for _, kw := range vlogKeywords {
		if strings.Contains(combined, kw) {
			return "Vlogs"
		}
	}

	// ── 22. Documentary ──
	for _, kw := range documentaryKeywords {
		if strings.Contains(combined, kw) {
			return "Documentary"
		}
	}

	// ── Default Systematic Selection ──
	return "General"
}
