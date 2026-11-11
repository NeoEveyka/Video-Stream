import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:encrypt/encrypt.dart' as enc;
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'backend_extractor_service.dart';
import 'study_key_service.dart';
import 'extractors/models/bulk_media_item.dart';

import 'extractors/models/bulk_extraction_result.dart';
import 'extractors/models/extraction_result.dart';
import 'plugin_service.dart';
import 'domain_resolver_service.dart';
import 'hotpic_service.dart';
import 'kamababa_service.dart';
import 'desi49_service.dart';
import 'mydesi_service.dart';
import '../models/desi49_model.dart';
import '../models/mydesi_model.dart';
import 'xhamster_service.dart';
import '../models/xhamster_model.dart';
import 'framextv_stream_extractor.dart';
import 'wowmovie_service.dart';
import '../models/wowmovie_model.dart';
import '../utils/constants.dart';
import 'webpage_metadata_service.dart';

export 'backend_extractor_service.dart';
export 'webpage_metadata_service.dart';
export 'extractors/models/bulk_media_item.dart';
export 'extractors/models/bulk_extraction_result.dart';
export 'extractors/models/extraction_result.dart';
export 'domain_resolver_service.dart';

/// Lightweight Client-side URL Service connected directly to Go Video Engine
class _ExtractionCacheEntry {
  final ExtractionResult result;
  final DateTime expiresAt;
  _ExtractionCacheEntry(this.result, {Duration ttl = const Duration(minutes: 20)})
      : expiresAt = DateTime.now().add(ttl);
  bool get isExpired => DateTime.now().isAfter(expiresAt);
}

class UrlExtractorService {
  static final Map<String, _ExtractionCacheEntry> _extractionMemoryCache = {};
  /// Comprehensive, deep heuristic and semantic category detection
  static String detectCategory(
    String url,
    String title, {
    bool isImage = false,
  }) {
    if (isImage) return 'Albums';
    final combined = "${url.toLowerCase()} ${title.toLowerCase()}";
    final urlLower = url.toLowerCase();
    final titleLower = title.toLowerCase();

    // ── 1. 18+ / Adult Deep Analysis (Highest Priority Safety Check) ──
    const adultDomains = [
      'pornhub', 'xvideos', 'xnxx', 'xhamster', 'spankbang', 'redtube', 'youporn', 'tube8', 'xtube',
      'eporner', 'beeg', 'tnaflix', 'drtuber', 'txxx', 'hclips', 'faphouse', 'onlyfans', 'fansly',
      'stripchat', 'chaturbate', 'camsoda', 'bongacams', 'livejasmin', 'myfreecams', 'flirt4free', 'cam4',
      'brazzers', 'bangbros', 'naughtyamerica', 'realitykings', 'mofos', 'evilangel', 'wicked', 'digitalplayground',
      'twistys', 'babes', 'fakehub', 'teamskeet', 'nubiles', 'kink.com', 'lustcinema', 'ullu', 'kooku',
      'primeplay', 'besharams', 'hotshots', 'rabbitmovies', 'huntersapp', 'cliffmovies', 'hotmanga',
      'nhentai', 'hentaihaven', 'hanime', 'rule34', 'hqporner', 'xvideos2', 'xhamster2', 'vidos', 'sexvid',
      'erome', 'cyberdrop', 'coomer', 'kemono', 'fapello', 'heavy-r', 'motherless', 'javhd', 'javlibrary',
      'javsub', 'missav', 'jable', 'supjav', 'javmost', 'daftsex', 'youjizz', 'slutload', 'empflix',
      '4tube', 'pornone', 'pussyspace', 'xfantasy', 'xmovies', 'desiuncut', 'desitales', 'fapnado',
      'kamareels', 'youx', 'kamababa', 'indiansexstories', 'bhabhixxx', 'desisex', 'hotsex', 'xhamsterlive',
      'streamporn', 'porn555', 'tubegalore', 'pornhat', 'gotporn', 'upornia', 'pimpbunny',
    ];

    for (final domain in adultDomains) {
      if (urlLower.contains(domain)) return "18+ / Adult";
    }

    const adultKeywords = [
      '18+', '18 +', '18plus', '18-plus', 'adult', 'nsfw', 'xxx', 'porn', 'porno', 'sex',
      'sexy', 'erotic', 'erotica', 'nude', 'nudity', 'nudes', 'naked', 'uncensored', 'leaked',
      'leak', 'mms', 'scandal', 'boobs', 'tits', 'pussy', 'dick', 'cock', 'blowjob', 'anal',
      'creampie', 'hardcore', 'softcore', 'milf', 'hentai', 'ecchi', 'camwhores', 'stripper',
      'striptease', 'twerk', 'sensual', 'horny', 'lust', 'swinger', 'voyeur', 'fetish', 'bdsm',
      'playboy', 'penthouse', 'dirty', 'naughty', 'adults only', 'for adults', 'bhabhi', 'aunty',
      'chudai', 'suhagraat', 'desi sex', 'hot bhabhi', 'sexy bhabhi', 'desi porn', 'desi mms',
      'leaked mms', 'ullu original', 'kooku app', 'primeplay', 'hot video', 'hot reel', 'hot photo',
      'hot scene', 'bed scene', 'bold scene', 'lip lock', 'smooch', 'kissing scene', 'intimate scene',
      'exposed', 'hot romance 18+', '18+ web series', 'adult scene', 'sensual dance',
    ];

    for (final kw in adultKeywords) {
      if (combined.contains(kw)) return "18+ / Adult";
    }

    // ── 2. Shorts / Reels Detection ──
    if (urlLower.contains('/shorts/') ||
        urlLower.contains('/reel/') ||
        urlLower.contains('/reels/') ||
        urlLower.contains('tiktok.com') ||
        urlLower.contains('pin.it') ||
        urlLower.contains('snapchat.com') ||
        titleLower.contains('#shorts') ||
        titleLower.contains('#reel') ||
        titleLower.contains('#reels')) {
      return "Shorts / Reels";
    }

    // ── 3. Trailers ──
    const trailerKeywords = [
      'official trailer', 'trailer', 'teaser', 'official teaser', 'first look', 'motion poster',
      'sneak peek', 'launch promo', 'announcement trailer', 'trailer launch', 'final trailer',
    ];
    for (final kw in trailerKeywords) {
      if (titleLower.contains(kw) || urlLower.contains(kw)) {
        return "Trailers";
      }
    }

    // ── 4. Anime ──
    const animeDomains = [
      'crunchyroll.com', 'funimation.com', 'gogoanime', '9anime', 'zoro.to', 'aniwatch', 'animepahe', 'myanimelist.net',
    ];
    for (final domain in animeDomains) {
      if (urlLower.contains(domain)) return "Anime";
    }
    const animeKeywords = [
      'anime', 'manga', 'otaku', 'naruto', 'one piece', 'dragon ball', 'attack on titan', 'demon slayer',
      'jujutsu kaisen', 'bleach', 'death note', 'my hero academia', 'chainsaw man', 'tokyo ghoul',
      'hunter x hunter', 'solo leveling', 'boruto', 'anime episode', 'anime eng sub', 'anime hindi dub', 'ova', 'amv',
    ];
    for (final kw in animeKeywords) {
      if (combined.contains(kw)) return "Anime";
    }

    // ── 5. Music ──
    const musicDomains = [
      'spotify.com', 'soundcloud.com', 'gaana.com', 'jiosaavn.com', 'wynk.in', 'audiomack.com', 'bandcamp.com', 'mixcloud.com',
    ];
    for (final domain in musicDomains) {
      if (urlLower.contains(domain)) return "Music";
    }
    const musicKeywords = [
      'song', 'songs', 'music', 'audio', 'mp3', 'soundtrack', 'ost', 'lyrics', 'lyrical', 'remix',
      'dj remix', 'lofi', 'slowed reverb', 'slowed + reverb', 'bass boosted', 'acoustic', 'unplugged',
      'album audio', 'live concert', 'orchestra', 'instrumental', 'cover song', 'gaana', 'geet', 't-series',
      'speed records', 'vevo', 'zee music', 'official track', 'music video', 'singer',
    ];
    for (final kw in musicKeywords) {
      if (combined.contains(kw)) return "Music";
    }

    // ── 6. TV Series / Episodes ──
    final seriesRegex = RegExp(r'\b(s\d{1,2}\s*e\d{1,2}|season\s*\d+|episode\s*\d+|ep\s*\d+|web\s*series|tv\s*series|k-drama|kdrama|c-drama|serial|full\s*episode)\b', caseSensitive: false);
    if (seriesRegex.hasMatch(titleLower)) {
      return "TV Series";
    }
    const seriesKeywords = [
      'season 1', 'season 2', 'season 3', 'season 4', 'season 5',
      'episode 1', 'episode 2', 'episode 3', 'episode 4', 'episode 5',
      'web series', 'tv series', 'tv show', 'k-drama', 'kdrama', 'c-drama', 'serial', 'full episode',
    ];
    for (final kw in seriesKeywords) {
      if (combined.contains(kw)) return "TV Series";
    }

    // ── 7. Movies ──
    const movieKeywords = [
      'full movie', 'hd movie', 'hindi movie', 'bollywood movie', 'hollywood movie', 'south movie',
      'tamil movie', 'telugu movie', 'punjabi movie', 'hindi dubbed movie', '720p bluray', '1080p web-dl',
      '4k uhd movie', 'box office', 'blockbuster film', 'feature film', 'cinema hall', 'mkvfun', 'full hd movie',
    ];
    for (final kw in movieKeywords) {
      if (combined.contains(kw)) return "Movies";
    }

    // ── 8. Gaming ──
    const gamingDomains = [
      'twitch.tv', 'steamcommunity.com', 'steampowered.com', 'roblox.com', 'ign.com', 'gamespot.com', 'epicgames.com',
    ];
    for (final domain in gamingDomains) {
      if (urlLower.contains(domain)) return "Gaming";
    }
    const gamingKeywords = [
      'gameplay', 'walkthrough', 'lets play', 'gaming', 'gamer', 'game stream', 'esports', 'speedrun',
      'gta 5', 'gta v', 'gta 6', 'pubg', 'bgmi', 'free fire', 'minecraft', 'roblox', 'valorant',
      'csgo', 'cs2', 'counter strike', 'fortnite', 'call of duty', 'warzone', 'apex legends', 'god of war',
      'elden ring', 'cyberpunk', 'playstation', 'ps5', 'xbox', 'nintendo switch',
    ];
    for (final kw in gamingKeywords) {
      if (combined.contains(kw)) return "Gaming";
    }

    // ── 9. Sports ──
    const sportsDomains = [
      'espn.com', 'cricbuzz.com', 'espncricinfo.com', 'nba.com', 'fifa.com', 'uefa.com', 'wwe.com', 'formula1.com',
    ];
    for (final domain in sportsDomains) {
      if (urlLower.contains(domain)) return "Sports";
    }
    const sportsKeywords = [
      'match highlights', 'full match', 'cricket match', 'ipl 202', 'world cup', 't20', 'test match',
      'wicket', 'sixes', 'century', 'football match', 'goal', 'premier league', 'champions league',
      'la liga', 'messi', 'ronaldo', 'virat kohli', 'rohit sharma', 'ms dhoni', 'nba highlights',
      'wimbledon', 'wwe raw', 'wwe smackdown', 'wrestling', 'badminton', 'olympics', 'formula 1',
    ];
    for (final kw in sportsKeywords) {
      if (combined.contains(kw)) return "Sports";
    }

    // ── 10. News & Politics ──
    const newsDomains = [
      'bbc.com', 'cnn.com', 'ndtv.com', 'aajtak.in', 'abplive.com', 'indiatoday.in', 'thehindu.com', 'timesofindia', 'reuters.com', 'aljazeera.com',
    ];
    for (final domain in newsDomains) {
      if (urlLower.contains(domain)) return "News & Politics";
    }
    const newsKeywords = [
      'breaking news', 'live news', 'bulletin', 'headline', 'press conference', 'parliament',
      'election results', 'narendra modi', 'bjp', 'congress', 'rahul gandhi', 'white house',
      'president', 'prime minister', 'supreme court', 'geopolitics', 'war update', 'budget 202',
    ];
    for (final kw in newsKeywords) {
      if (combined.contains(kw)) return "News & Politics";
    }

    // ── 11. Podcasts ──
    const podcastKeywords = [
      'podcast', 'podcast episode', 'interview with', 'exclusive interview', 'talk show', 'deep conversation',
      'beerbiceps', 'joe rogan', 'lex fridman', 'unfiltered podcast',
    ];
    for (final kw in podcastKeywords) {
      if (combined.contains(kw)) return "Podcasts";
    }

    // ── 12. Educational ──
    const educationalDomains = [
      'coursera.org', 'udemy.com', 'edx.org', 'khanacademy.org', 'unacademy.com', 'byjus.com', 'physicswallah', 'geeksforgeeks', 'w3schools', 'leetcode',
    ];
    for (final domain in educationalDomains) {
      if (urlLower.contains(domain)) return "Educational";
    }
    const educationalKeywords = [
      'lecture', 'tutorial', 'course', 'learn in', 'full course', 'coding', 'programming', 'flutter',
      'python tutorial', 'javascript', 'react', 'html css', 'java', 'data structures', 'algorithms',
      'class 10', 'class 12', 'jee mains', 'neet exam', 'upsc preparation', 'ssc cgl', 'physics',
      'chemistry', 'mathematics', 'biology', 'history lesson', 'study tips',
    ];
    for (final kw in educationalKeywords) {
      if (combined.contains(kw)) return "Educational";
    }

    // ── 13. Science & Technology ──
    const techDomains = [
      'techcrunch.com', 'theverge.com', 'wired.com', 'gsmarena.com', 'nasa.gov', 'isro.gov.in',
    ];
    for (final domain in techDomains) {
      if (urlLower.contains(domain)) return "Science & Technology";
    }
    const techKeywords = [
      'tech review', 'smartphone unboxing', 'gadget review', 'iphone', 'samsung galaxy', 'ai tool',
      'chatgpt', 'artificial intelligence', 'quantum computing', 'robotics', 'space exploration',
      'nasa', 'isro rocket launch', 'spacex', 'gpu review', 'nvidia rtx', 'processor', 'intel vs amd', 'tech news',
    ];
    for (final kw in techKeywords) {
      if (combined.contains(kw)) return "Science & Technology";
    }

    // ── 14. Comedy ──
    const comedyKeywords = [
      'comedy', 'funny', 'standup comedy', 'stand up', 'roast', 'meme compilation', 'prank video',
      'comedy sketch', 'jokes', 'laughter', 'hilarious', 'funny moments', 'carryminati', 'bb ki vines',
      'ashish chanchlani', 'harsh beniwal', 'samay raina', 'bassi', 'zakir khan',
    ];
    for (final kw in comedyKeywords) {
      if (combined.contains(kw)) return "Comedy";
    }

    // ── 15. Cooking & Food ──
    const cookingKeywords = [
      'recipe', 'cooking', 'how to cook', 'how to make', 'street food', 'food vlog', 'food review',
      'food challenge', 'biryani recipe', 'paneer recipe', 'cake recipe', 'chef', 'kitchen', 'delicious',
      'tasty dish', 'street food tour', 'village cooking', 'masterchef', 'mukbang',
    ];
    for (final kw in cookingKeywords) {
      if (combined.contains(kw)) return "Cooking & Food";
    }

    // ── 16. Fitness & Health ──
    const fitnessKeywords = [
      'workout', 'gym workout', 'fitness', 'exercise', 'bodybuilding', 'weight loss', 'fat loss',
      'muscle gain', 'yoga', 'pranayama', 'diet plan', 'protein', 'biceps workout', 'chest workout',
      'six pack', 'calisthenics', 'cardio', 'health tips',
    ];
    for (final kw in fitnessKeywords) {
      if (combined.contains(kw)) return "Fitness & Health";
    }

    // ── 17. Autos & Vehicles ──
    const autosKeywords = [
      'car review', 'bike review', 'supercar', 'hypercar', 'test drive', 'top speed test', 'drag race',
      'exhaust sound', 'mileage test', 'modified car', 'moto vlog', 'motovlog', 'bmw', 'audi', 'mercedes',
      'ferrari', 'lamborghini', 'toyota fortuner', 'royal enfield', 'ktm duke',
    ];
    for (final kw in autosKeywords) {
      if (combined.contains(kw)) return "Autos & Vehicles";
    }

    // ── 18. Beauty & Fashion ──
    const beautyKeywords = [
      'makeup tutorial', 'skincare routine', 'fashion haul', 'outfit ideas', 'haul video', 'meesho haul',
      'myntra haul', 'zara haul', 'hair style', 'haircut', 'glow up', 'grooming tips', 'beauty hacks',
    ];
    for (final kw in beautyKeywords) {
      if (combined.contains(kw)) return "Beauty & Fashion";
    }

    // ── 19. Travel & Events ──
    const travelKeywords = [
      'travel vlog', 'travel guide', 'places to visit', 'top 10 places', 'road trip', 'solo travel',
      'tour guide', 'hotel tour', 'resort tour', 'backpacking', 'manali trip', 'goa trip', 'ladakh',
      'wanderlust', 'festival celebration', 'concert tour',
    ];
    for (final kw in travelKeywords) {
      if (combined.contains(kw)) return "Travel & Events";
    }

    // ── 20. Pets & Animals ──
    const petsKeywords = [
      'dog', 'puppy', 'cat', 'kitten', 'cute animals', 'funny animals', 'pets', 'wildlife', 'safari',
      'lion', 'tiger', 'elephant', 'animal rescue', 'national geographic wild',
    ];
    for (final kw in petsKeywords) {
      if (combined.contains(kw)) return "Pets & Animals";
    }

    // ── 21. Vlogs ──
    const vlogKeywords = [
      'vlog', 'vlogs', 'daily vlog', 'family vlog', 'lifestyle vlog', 'day in my life', 'morning routine',
      'routine', 'spending 24 hours', 'sourav joshi', 'flying beast',
    ];
    for (final kw in vlogKeywords) {
      if (combined.contains(kw)) return "Vlogs";
    }

    // ── 22. Documentary ──
    const documentaryKeywords = [
      'documentary', 'docuseries', 'investigative documentary', 'real story of', 'untold story', 'biography',
      'history documentary', 'discovery channel', 'national geographic',
    ];
    for (final kw in documentaryKeywords) {
      if (combined.contains(kw)) return "Documentary";
    }

    // ── Default Systematic Selection ──
    return "General";
  }

  /// Extracts all valid http/https URLs from a given multiline or mixed text string
  static List<String> extractAllUrlsFromText(String text) {
    final regExp = RegExp(r'https?://[^\s<>"{}|\\^`]+', caseSensitive: false);
    final matches = regExp.allMatches(text);
    final List<String> urls = [];
    for (final m in matches) {
      final u = m.group(0)?.trim();
      if (u != null && u.isNotEmpty && !urls.contains(u)) {
        urls.add(u);
      }
    }
    return urls;
  }

  /// Builds a BulkExtractionResult for a list of URLs
  static BulkExtractionResult createBulkResultFromUrls(
    List<String> urls, {
    String? defaultTitle,
  }) {
    final List<BulkMediaItem> items = [];
    final List<String> videoUrls = [];
    final List<String> imageUrls = [];

    for (int i = 0; i < urls.length; i++) {
      final u = urls[i];
      final title = extractTitleFromUrl(u);
      final ytThumb = getYouTubeThumbnail(u);
      final isImg = _isImageUrl(u);

      if (isImg) {
        imageUrls.add(u);
      } else {
        videoUrls.add(u);
      }

      final isDirectStream = u.toLowerCase().contains('.mp4') ||
          u.toLowerCase().contains('.m3u8') ||
          u.toLowerCase().contains('bunny-cdn');

      String effectiveThumb = ytThumb.isNotEmpty ? ytThumb : (isImg ? u : '');
      String? effectiveExtractedStream = isDirectStream ? u : null;

      if (isTelegramUrl(u)) {
        final tgParsed = parseTelegramUrl(u);
        if (tgParsed != null) {
          final backendBase = AppConstants.telegramStreamerUrl.replaceAll(RegExp(r'/+$'), '');
          effectiveExtractedStream = "$backendBase/stream/${tgParsed.chatTarget}/${tgParsed.messageId}";
          effectiveThumb = "$backendBase/thumb/${tgParsed.chatTarget}/${tgParsed.messageId}";
        }
      }

      items.add(
        BulkMediaItem(
          title: title.isNotEmpty ? title : "Item ${i + 1}",
          originalUrl: u,
          extractedMp4Url: effectiveExtractedStream,
          thumbnailUrl: effectiveThumb,
          category: detectCategory(
            u,
            title.isNotEmpty ? title : "Item ${i + 1}",
            isImage: isImg,
          ),
          isImage: isImg,
        ),
      );
    }

    return BulkExtractionResult(
      success: true,
      title: defaultTitle ?? "Bulk Extracted Links",
      items: items,
      videoUrls: videoUrls,
      imageUrls: imageUrls,
      message: "Parsed ${urls.length} links for bulk upload.",
    );
  }

  static bool _isImageUrl(String url) {
    final lower = url.toLowerCase();
    return lower.contains('.jpg') ||
        lower.contains('.jpeg') ||
        lower.contains('.png') ||
        lower.contains('.webp') ||
        lower.contains('.gif');
  }

  static Future<String?> extractDirectImageUrl(String rawUrl) async {
    try {
      final res = await extractMediaUrl(rawUrl);
      if (res.thumbnailUrl != null && res.thumbnailUrl!.isNotEmpty) {
        return res.thumbnailUrl;
      }
      if (res.extractedMp4Url != null &&
          res.extractedMp4Url!.isNotEmpty &&
          _isImageUrl(res.extractedMp4Url!)) {
        return res.extractedMp4Url;
      }
    } catch (_) {}
    return null;
  }

  static bool isVidCloudStyle(String url) {
    return url.toLowerCase().contains('vidcloud');
  }

  static Future<BulkExtractionResult> extractVidCloudLectures(String rawUrl) async {
    return createBulkResultFromUrls([rawUrl]);
  }

  static bool isMkvFunStyle(String url) {
    return url.toLowerCase().contains('mkvfun') || url.toLowerCase().contains('ok.ru/video');
  }

  static Future<BulkExtractionResult> extractMkvFunEpisodes(String rawUrl) async {
    return createBulkResultFromUrls([rawUrl]);
  }

  static Future<BulkExtractionResult> extractBulkAlbum(String rawUrl) async {
    if (DomainResolverService.isHotPicUrl(rawUrl) || rawUrl.contains('hotpic')) {
      try {
        final detail = await HotPicService.instance.fetchAlbumDetail(rawUrl);
        if (detail != null && detail.items.isNotEmpty) {
          final items = detail.items.map((it) => BulkMediaItem(
            title: it.title.isNotEmpty ? it.title : detail.album.title,
            originalUrl: it.contentUrl,
            extractedMp4Url: it.isVideo ? it.contentUrl : null,
            thumbnailUrl: it.thumbnailUrl,
            category: it.isVideo ? 'HotPic Video' : 'HotPic Photo',
            isImage: !it.isVideo,
          )).toList();

          return BulkExtractionResult(
            success: true,
            title: detail.album.title,
            thumbnailUrl: detail.album.coverUrl,
            coverUrl: detail.album.coverUrl,
            imageUrls: detail.images.map((i) => i.contentUrl).toList(),
            videoUrls: detail.videos.map((v) => v.contentUrl).toList(),
            items: items,
            message: 'Extracted ${detail.items.length} items from HotPic',
          );
        }
      } catch (e) {
        debugPrint("extractBulkAlbum HotPic error: $e");
      }
    }
    return createBulkResultFromUrls([rawUrl]);
  }

  static String cleanUrl(String url) {
    String u = url.trim();
    if (u.startsWith('"') && u.endsWith('"')) u = u.substring(1, u.length - 1);
    if (u.startsWith("'") && u.endsWith("'")) u = u.substring(1, u.length - 1);
    u = u.replaceAll(r'\/', '/');
    u = u.replaceAll('&amp;', '&');
    u = u.replaceAll('&amp%3B', '&');
    u = u.replaceAll('&amp%3b', '&');
    return u;
  }

  static String cleanPornhubThumbnailUrl(String url) => cleanThumbnailUrl(url);
  static bool isPermanentPornhubThumbnail(String url) => true;

  /// Cleans and resolves a 100% permanent thumbnail URL (unescaping, stripping expiring tokens)
  static String cleanThumbnailUrl(String thumbUrl, {String? originalUrl}) {
    String u = thumbUrl.trim();
    if (u.isEmpty) return u;

    // Unescape HTML entities like &amp;
    u = u.replaceAll('&amp;', '&');

    // Unescape JSON escaped slashes
    u = u.replaceAll(r'\/', '/');

    // If originalUrl or thumb is YouTube, always return permanent hqdefault.jpg
    if (originalUrl != null &&
        (originalUrl.contains('youtube.com') || originalUrl.contains('youtu.be'))) {
      final ytThumb = getYouTubeThumbnail(originalUrl);
      if (ytThumb.isNotEmpty) return ytThumb;
    }
    if (u.contains('youtube.com') || u.contains('youtu.be') || u.contains('ytimg.com')) {
      final ytThumb = getYouTubeThumbnail(u);
      if (ytThumb.isNotEmpty) return ytThumb;
    }

    // Protocol-relative URL
    if (u.startsWith('//')) {
      u = 'https:$u';
    }

    // Strip expiring token query params if on known permanent CDNs
    if (!u.contains('/proxy?url=')) {
      final uri = Uri.tryParse(u);
      if (uri != null && uri.hasQuery) {
        final q = uri.query.toLowerCase();
        if (q.contains('token') ||
            q.contains('expire') ||
            q.contains('ttl') ||
            q.contains('timestamp') ||
            q.contains('session')) {
          u = "${uri.scheme}://${uri.host}${uri.path}";
        }
      }
    }

    return u;
  }

  static Future<String> ensurePermanentThumbnail(String thumbUrl, {String? keyId}) async {
    return cleanThumbnailUrl(thumbUrl);
  }

  static String? extractYouTubeVideoId(String url) =>
      WebpageMetadataService.extractYouTubeVideoId(url);

  static String getYouTubeThumbnail(String url) =>
      WebpageMetadataService.getYouTubeThumbnail(url);

  static String extractTitleFromUrl(String url) {
    try {
      final uri = Uri.parse(url);
      final lastPart = uri.pathSegments.isNotEmpty ? uri.pathSegments.last : uri.host;
      return lastPart.replaceAll(RegExp(r'[-_]'), ' ').replaceAll(RegExp(r'\.[a-zA-Z0-9]+$'), '');
    } catch (_) {
      return "Video Item";
    }
  }

  static bool shouldSaveExtractedUrl(String url) {
    final lower = url.toLowerCase();
    if (lower.contains('/embed/') ||
        lower.contains('player.vimeo.com') ||
        lower.contains('iframe') ||
        lower.contains('youtube.com/watch') ||
        lower.contains('youtu.be/')) {
      return false;
    }
    return lower.contains('.mp4') ||
        lower.contains('.m3u8') ||
        lower.contains('.webm') ||
        lower.contains('.mov') ||
        lower.contains('.mkv') ||
        lower.contains('dlink') ||
        lower.contains('cdn') ||
        lower.contains('token=') ||
        lower.contains('/proxy?url=') ||
        lower.contains('/stream/') || // Telegram streamer direct HTTP stream
        lower.contains('/download/');
  }

  // ── Primary Media Extraction Router (Fast-Path Local + Go Backend Engine) ─

  static Future<ExtractionResult> extractMediaUrl(
    String rawUrl, {
    bool forceDirectOnly = false,
    bool forceRefresh = false,
  }) async {
    final clean = cleanUrl(rawUrl);
    if (clean.isEmpty) {
      return ExtractionResult(success: false, message: "URL is empty");
    }

    if (!forceRefresh) {
      final cached = _extractionMemoryCache[clean];
      if (cached != null && !cached.isExpired && cached.result.success) {
        return cached.result;
      }
    }

    final res = await _extractMediaUrlUncached(
      clean,
      forceDirectOnly: forceDirectOnly,
      forceRefresh: forceRefresh,
    );

    if (res.success) {
      if (_extractionMemoryCache.length >= 300) {
        _extractionMemoryCache.removeWhere((_, e) => e.isExpired);
        if (_extractionMemoryCache.length >= 300) {
          final keysToRemove = _extractionMemoryCache.keys.take(60).toList();
          for (final k in keysToRemove) {
            _extractionMemoryCache.remove(k);
          }
        }
      }
      _extractionMemoryCache[clean] = _ExtractionCacheEntry(res);
    }
    return res;
  }

  static Future<ExtractionResult> _extractMediaUrlUncached(
    String clean, {
    bool forceDirectOnly = false,
    bool forceRefresh = false,
  }) async {
    Uri? uri;
    try {
      uri = Uri.parse(clean);
    } catch (_) {
      return ExtractionResult(success: false, message: "Invalid URL syntax");
    }

    // 1. Direct Video File Fast-Path (Instant 0ms playback)
    final path = uri.path.toLowerCase();
    if (path.endsWith('.mp4') ||
        path.endsWith('.m3u8') ||
        path.endsWith('.webm') ||
        path.endsWith('.mov') ||
        path.endsWith('.mkv')) {
      final isHotPic = DomainResolverService.isHotPicUrl(clean) || clean.contains('hotpic');
      final directThumbnail = isHotPic
          ? DomainResolverService.buildHotPicThumbnailUrl(uri.toString())
          : getYouTubeThumbnail(clean);
      return ExtractionResult(
        success: true,
        extractedMp4Url: uri.toString(),
        title: extractTitleFromUrl(clean),
        thumbnailUrl: directThumbnail,
        message: "Direct video stream detected! Saved for instant play.",
      );
    }

    // 1b. Active Community Plugins Interceptor Hook
    try {
      final pluginResult = await PluginService.instance.tryExtractWithPlugins(clean);
      if (pluginResult != null && pluginResult.success) {
        return pluginResult;
      }
    } catch (e) {
      debugPrint("Community plugin extraction note: $e");
    }

    // 1c. HotPic / Kiwi Light-Speed Fast-Path (Instant Direct Stream + Local Scrape + Backend Fallback)
    if (DomainResolverService.isHotPicUrl(clean) || clean.contains('hotpic')) {
      // Direct stream link (0ms)
      if (clean.toLowerCase().endsWith('.mp4') ||
          clean.toLowerCase().contains('.mp4?') ||
          clean.startsWith('/videos/') ||
          clean.startsWith('/uploads/')) {
        final directUrl = DomainResolverService.buildHotPicFullUrl(clean);
        return ExtractionResult(
          success: true,
          extractedMp4Url: directUrl,
          title: extractTitleFromUrl(directUrl).isNotEmpty ? extractTitleFromUrl(directUrl) : "HotPic Video",
          thumbnailUrl: DomainResolverService.buildHotPicThumbnailUrl(directUrl),
          category: "18+ / Adult",
          headers: const {
            'Referer': 'https://hotpic2.cc/',
            'Origin': 'https://hotpic2.cc',
            'User-Agent':
                'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36',
          },
          message: "HotPic stream ready in 0ms ⚡",
        );
      }

      // Priority 1: High-Speed Client-side HotPicService single video extraction (< 1s, direct device scraping)
      try {
        final localResult = await HotPicService.instance.extractSingleVideo(clean);
        if (localResult != null && localResult.success) {
          return localResult;
        }
      } catch (e) {
        debugPrint("Local HotPic extraction fallback: $e");
      }

      // Priority 2: Go Backend Engine fallback (quick 2.5s timeout)
      try {
        final backendResult = await BackendExtractorService.extract(clean, forceRefresh: forceRefresh)
            .timeout(const Duration(milliseconds: 2500));
        if (backendResult.success &&
            backendResult.extractedMp4Url != null &&
            backendResult.extractedMp4Url!.isNotEmpty) {
          return _sanitizeExtractionResult(backendResult);
        }
      } catch (e) {
        debugPrint("Go Backend HotPic extraction error: $e");
      }
    }

    // 1d. KamaBaba Light-Speed Fast-Path (Go Backend Microservice + Scraper Fallback)
    if (clean.contains('kamababa') || clean.contains('kamareels')) {
      // Direct stream link (0ms)
      if (clean.toLowerCase().endsWith('.mp4') || clean.toLowerCase().contains('.mp4?')) {
        return ExtractionResult(
          success: true,
          extractedMp4Url: clean,
          title: extractTitleFromUrl(clean).isNotEmpty ? extractTitleFromUrl(clean) : "KamaBaba Video",
          thumbnailUrl: "",
          category: "18+ / Adult",
          headers: const {
            'Referer': 'https://www.mykamababa.com/',
            'User-Agent':
                'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36',
          },
          message: "KamaBaba stream ready ⚡",
        );
      }

      // Priority 1: High-Performance Go Backend Engine
      try {
        final backendResult = await BackendExtractorService.extract(clean, forceRefresh: forceRefresh)
            .timeout(const Duration(seconds: 4));
        if (backendResult.success &&
            backendResult.extractedMp4Url != null &&
            backendResult.extractedMp4Url!.isNotEmpty) {
          return _sanitizeExtractionResult(backendResult);
        }
      } catch (e) {
        debugPrint("Go Backend KamaBaba extraction note: $e");
      }

      // Priority 2: Client-side KamaBabaService extraction
      try {
        final detail = await KamaBabaService.instance.fetchVideoDetailByUrl(clean);
        if (detail != null && detail.hasDirectStream) {
          return ExtractionResult(
            success: true,
            extractedMp4Url: detail.streamUrl,
            title: detail.video.title,
            thumbnailUrl: detail.video.posterUrl,
            category: "18+ / Adult",
            duration: detail.video.duration,
            headers: const {
              'Referer': 'https://www.mykamababa.com/',
              'User-Agent':
                  'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36',
            },
            message: "Extracted via KamaBaba Engine ⚡",
          );
        }
      } catch (e) {
        debugPrint("Local KamaBaba extraction note: $e");
      }
    }

    // 1d-2. Desi49 Dedicated Fast-Path (Instant Client-side Extraction + Proxy Shield)
    if (clean.contains('desi49.nl') || clean.contains('desi49')) {
      // Direct stream link (0ms)
      if (clean.toLowerCase().endsWith('.mp4') || clean.toLowerCase().contains('.mp4?')) {
        final proxied = BackendExtractorService.getProxiedStreamUrl(clean, referer: 'https://www.desi49.nl/');
        return ExtractionResult(
          success: true,
          extractedMp4Url: proxied,
          title: extractTitleFromUrl(clean).isNotEmpty ? extractTitleFromUrl(clean) : "Desi49 Video",
          thumbnailUrl: "",
          category: "18+ / Adult",
          headers: const {
            'Referer': 'https://www.desi49.nl/',
            'Origin': 'https://www.desi49.nl',
            'User-Agent':
                'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36',
          },
          message: "Desi49 stream ready ⚡",
        );
      }

      // Priority 1: High-Speed Client-side Desi49Service extraction
      try {
        final dummy = Desi49VideoItem(
          id: clean.hashCode.abs().toString(),
          title: 'Desi49 Video',
          url: clean,
          posterUrl: '',
        );
        final streamCand = await Desi49Service.instance.resolveStreamFast(dummy);
        if (streamCand != null && streamCand.isNotEmpty) {
          final proxied = BackendExtractorService.getProxiedStreamUrl(streamCand, referer: 'https://www.desi49.nl/');
          return ExtractionResult(
            success: true,
            extractedMp4Url: proxied,
            title: extractTitleFromUrl(clean).isNotEmpty ? extractTitleFromUrl(clean) : "Desi49 HD Video",
            thumbnailUrl: "",
            category: "18+ / Adult",
            headers: const {
              'Referer': 'https://www.desi49.nl/',
              'Origin': 'https://www.desi49.nl',
              'User-Agent':
                  'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36',
            },
            message: "Extracted via Desi49 Engine ⚡",
          );
        }
      } catch (e) {
        debugPrint("Local Desi49 extraction note: $e");
      }
    }

    // 1d-3. Mydesi Dedicated Fast-Path (Instant Client-side Extraction + Proxy Shield)
    if (clean.contains('mydesi.net') || clean.contains('mydesi') || clean.contains('p4455.com')) {
      // Direct stream link (0ms)
      if (clean.toLowerCase().endsWith('.mp4') || clean.toLowerCase().contains('.mp4?')) {
        final proxied = BackendExtractorService.getProxiedStreamUrl(clean, referer: 'https://p4455.com/');
        return ExtractionResult(
          success: true,
          extractedMp4Url: proxied,
          title: extractTitleFromUrl(clean).isNotEmpty ? extractTitleFromUrl(clean) : "Mydesi Video",
          thumbnailUrl: "",
          category: "18+ / Adult",
          headers: const {
            'Referer': 'https://p4455.com/',
            'Origin': 'https://p4455.com',
            'User-Agent':
                'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36',
          },
          message: "Mydesi stream ready ⚡",
        );
      }

      // Priority 1: High-Speed Client-side MydesiService extraction
      try {
        final dummy = MydesiVideoItem(
          id: clean.hashCode.abs().toString(),
          title: 'Mydesi Video',
          url: clean,
          posterUrl: '',
        );
        final streamCand = await MydesiService.instance.resolveStreamFast(dummy);
        if (streamCand != null && streamCand.isNotEmpty) {
          final proxied = streamCand.contains('/proxy?url=')
              ? streamCand
              : BackendExtractorService.getProxiedStreamUrl(streamCand, referer: 'https://p4455.com/');
          return ExtractionResult(
            success: true,
            extractedMp4Url: proxied,
            title: extractTitleFromUrl(clean).isNotEmpty ? extractTitleFromUrl(clean) : "Mydesi HD Video",
            thumbnailUrl: "",
            category: "18+ / Adult",
            headers: const {
              'Referer': 'https://p4455.com/',
              'Origin': 'https://p4455.com',
              'User-Agent':
                  'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36',
            },
            message: "Extracted via Mydesi Engine ⚡",
          );
        }
      } catch (e) {
        debugPrint("Local Mydesi extraction note: $e");
      }
    }

    // 1e. FrameXTV Official Backend Engine Fast-Path (Direct HLS/MP4 Resolution)
    if (clean.contains('framextv.cc') ||
        clean.contains('framextv.xyz') ||
        clean.contains('framextv.tech') ||
        clean.contains('framextv.pro')) {
      try {
        final movieMatch = RegExp(r'/(?:embed/movie|movie)/(\d+)').firstMatch(clean);
        final tvMatch = RegExp(r'/(?:embed/tv|tv)/(\d+)(?:/(\d+))?(?:/(\d+))?').firstMatch(clean);
        final idMatch = RegExp(r'framextv_(\d+)(?:_(\d+)_(\d+))?').firstMatch(clean);

        int? tmdbId;
        bool isTv = clean.toLowerCase().contains('/tv/') || clean.toLowerCase().contains('type=tv');
        int season = 1;
        int episode = 1;

        if (movieMatch != null) {
          isTv = false;
          tmdbId = int.tryParse(movieMatch.group(1)!);
        } else if (tvMatch != null) {
          isTv = true;
          tmdbId = int.tryParse(tvMatch.group(1)!);
          season = int.tryParse(tvMatch.group(2) ?? '1') ?? 1;
          episode = int.tryParse(tvMatch.group(3) ?? '1') ?? 1;
        } else if (idMatch != null) {
          tmdbId = int.tryParse(idMatch.group(1)!);
          if (idMatch.group(2) != null) {
            season = int.tryParse(idMatch.group(2)!) ?? 1;
            isTv = true;
          }
          if (idMatch.group(3) != null) {
            episode = int.tryParse(idMatch.group(3)!) ?? 1;
            isTv = true;
          }
        }

        if (tmdbId != null) {
          final streamRes = await FrameXTVStreamExtractor.instance.resolveStream(
            serverId: FrameXTVStreamExtractor.defaultServer.id,
            mediaType: isTv ? 'tv' : 'movie',
            tmdbId: tmdbId,
            season: season,
            episode: episode,
          );

          if (streamRes.isDirectMedia && streamRes.url.isNotEmpty) {
            return ExtractionResult(
              success: true,
              extractedMp4Url: streamRes.url,
              qualities: streamRes.qualities,
              subtitles: streamRes.subtitles,
              title: isTv ? "FrameXTV TV (S${season}E$episode)" : "FrameXTV Movie",
              thumbnailUrl: "",
              category: isTv ? "Series" : "Movies",
              headers: streamRes.headers ?? const {'Referer': 'https://framextv.cc/'},
              message: "FrameXTV stream extracted ⚡",
            );
          }
        }
      } catch (e) {
        debugPrint("FrameXTV Fast-Path error in UrlExtractorService: $e");
      }
    }

    // 1f. WowMovie Backend Engine Fast-Path
    if (clean.contains('wowmovie.in') ||
        clean.contains('wowmovie.online') ||
        clean.contains('ultrashow.club') ||
        clean.contains('nxsha.space') ||
        clean.contains('modiplay.xyz') ||
        clean.contains('vidout.pages.dev') ||
        clean.contains('fmov.my') ||
        clean.contains('bingr.one') ||
        clean.contains('vidbolt.xyz') ||
        clean.contains('vidrift.net') ||
        clean.startsWith('wowmovie_')) {
      try {
        final tmdbMatch = RegExp(r'(?:[?&](?:tmdb_id|id|tmdb)=|/(?:movie|tv|embed/movie|embed/tv)/|wowmovie_)(\d+)').firstMatch(clean);
        if (tmdbMatch != null) {
          final tmdbId = int.tryParse(tmdbMatch.group(1)!);
          if (tmdbId != null && tmdbId > 0) {
            bool isTv = clean.toLowerCase().contains('/tv/') ||
                clean.toLowerCase().contains('type=series') ||
                clean.toLowerCase().contains('type=tv');
            int season = 1;
            int episode = 1;
            final sMatch = RegExp(r'(?:[?&](?:season|s)=|/tv/\d+/)([0-9]+)').firstMatch(clean);
            if (sMatch != null) season = int.tryParse(sMatch.group(1)!) ?? 1;
            final epMatch = RegExp(r'(?:[?&](?:episode|ep|e)=|/tv/\d+/\d+/)([0-9]+)').firstMatch(clean);
            if (epMatch != null) episode = int.tryParse(epMatch.group(1)!) ?? 1;

            final item = WowMovieItem(id: tmdbId, title: isTv ? 'WowMovie Series' : 'WowMovie Movie', mediaType: isTv ? 'tv' : 'movie');
            final streamRes = await WowMovieService.instance.resolveStream(item: item, season: season, episode: episode);
            if (streamRes.success && (streamRes.extractedMp4Url?.isNotEmpty ?? false)) {
              return streamRes;
            }
          }
        }
      } catch (e) {
        debugPrint("WowMovie Fast-Path error in UrlExtractorService: $e");
      }
    }

    // 2. YouTube Fast-Path (with real title/channel via oEmbed)
    if (clean.contains('youtube.com') || clean.contains('youtu.be')) {
      final ytResult = await WebpageMetadataService.extractYouTubeMetadata(clean);
      if (ytResult != null) {
        return ytResult;
      }
    }

    // 2d. Vimeo Fast-Path (oEmbed metadata + high-speed backend stream resolution)
    if (clean.contains('vimeo.com')) {
      final vimeoMeta = await WebpageMetadataService.extractVimeoMetadata(clean);
      try {
        final backendResult = await BackendExtractorService.extract(clean, forceRefresh: forceRefresh)
            .timeout(const Duration(seconds: 5));
        if (backendResult.success && backendResult.extractedMp4Url != null && backendResult.extractedMp4Url!.isNotEmpty) {
          return backendResult.copyWith(
            title: (vimeoMeta?.title != null && vimeoMeta!.title!.isNotEmpty && vimeoMeta.title != "Web Video")
                ? vimeoMeta.title
                : backendResult.title,
            thumbnailUrl: (vimeoMeta?.thumbnailUrl != null && vimeoMeta!.thumbnailUrl!.isNotEmpty)
                ? vimeoMeta.thumbnailUrl
                : backendResult.thumbnailUrl,
            category: "Vimeo",
            duration: vimeoMeta?.duration ?? backendResult.duration,
          );
        }
      } catch (_) {}
      if (vimeoMeta != null) return vimeoMeta;
    }

    // 2e. Dailymotion Fast-Path (oEmbed metadata + high-speed backend stream resolution)
    if (clean.contains('dailymotion.com') || clean.contains('dai.ly')) {
      final dmMeta = await WebpageMetadataService.extractDailymotionMetadata(clean);
      try {
        final backendResult = await BackendExtractorService.extract(clean, forceRefresh: forceRefresh)
            .timeout(const Duration(seconds: 5));
        if (backendResult.success && backendResult.extractedMp4Url != null && backendResult.extractedMp4Url!.isNotEmpty) {
          return backendResult.copyWith(
            title: (dmMeta?.title != null && dmMeta!.title!.isNotEmpty && dmMeta.title != "Web Video")
                ? dmMeta.title
                : backendResult.title,
            thumbnailUrl: (dmMeta?.thumbnailUrl != null && dmMeta!.thumbnailUrl!.isNotEmpty)
                ? dmMeta.thumbnailUrl
                : backendResult.thumbnailUrl,
            category: "Dailymotion",
          );
        }
      } catch (_) {}
      if (dmMeta != null) return dmMeta;
    }

    // 2e-2. Instagram Fast-Path (Reel/Post Shortcode + Cloudflare Proxy + Direct Stream)
    if (clean.contains('instagram.com') || clean.contains('instagr.am')) {
      try {
        final igResult = await _extractInstagram(clean, forceRefresh: forceRefresh);
        if (igResult != null && igResult.success) {
          return igResult;
        }
      } catch (e) {
        debugPrint("Instagram fast-path error: $e");
      }
    }

    // 2b. PWThor Fast-Path (Instant 0ms stream + live token headers + deep proxy resolution)
    if (clean.contains('pwthor.live') || clean.contains('penpencil.co') || clean.contains('pw.live')) {
      try {
        final uri = Uri.parse(clean);
        String targetStream = clean;
        final videoUrlParam = uri.queryParameters['VideoUrl'] ?? uri.queryParameters['videoUrl'] ?? uri.queryParameters['url'];
        if (videoUrlParam != null && videoUrlParam.isNotEmpty && (videoUrlParam.startsWith('http') || videoUrlParam.contains('.m3u8') || videoUrlParam.contains('.mp4'))) {
          targetStream = videoUrlParam;
        } else if (clean.contains('/watch')) {
          final batchId = uri.queryParameters['batchId'] ?? '';
          final subjectId = uri.queryParameters['SubjectId'] ?? uri.queryParameters['subjectId'] ?? '';
          final childId = uri.queryParameters['ChildId'] ?? uri.queryParameters['childId'] ?? '';

          if (batchId.isNotEmpty && subjectId.isNotEmpty) {
            try {
              final activeToken = await StudyKeyService.instance.getActiveToken();
              final proxyUrl = 'https://proxy.streamvideo.co.in/fetch/api.penpencil.co/v2/batches/$batchId/subject/$subjectId/contents?contentType=videos&page=1';
              final req = await HttpClient().getUrl(Uri.parse(proxyUrl)).timeout(const Duration(seconds: 6));
              req.headers.set('authorization', 'Bearer $activeToken');
              req.headers.set('client-id', '5eb393ee95fab7468a79d189');
              req.headers.set('client-type', 'WEB');
              req.headers.set('User-Agent', 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36');
              final res = await req.close().timeout(const Duration(seconds: 6));
              if (res.statusCode == 200) {
                final body = await res.transform(utf8.decoder).join();
                final j = jsonDecode(body);
                if (j['data'] is List) {
                  for (final item in j['data']) {
                    final iMap = Map<String, dynamic>.from(item);
                    final iId = iMap['_id']?.toString() ?? '';
                    final vDetails = iMap['videoDetails'] is Map ? iMap['videoDetails'] : {};
                    final vKey = vDetails['findKey']?.toString() ?? '';
                    if (childId.isEmpty || iId == childId || vKey == childId) {
                      final vUrl = iMap['url']?.toString() ?? vDetails['videoUrl']?.toString() ?? '';
                      if (vUrl.isNotEmpty && (vUrl.startsWith('http') || vUrl.contains('.m3u8') || vUrl.contains('.mp4'))) {
                        targetStream = vUrl;
                        break;
                      }
                    }
                  }
                }
              }
            } catch (_) {}
          }
        }

        final activeToken = await StudyKeyService.instance.getActiveToken();
        return ExtractionResult(
          success: true,
          extractedMp4Url: targetStream,
          title: extractTitleFromUrl(clean).isNotEmpty ? extractTitleFromUrl(clean) : "PWThor Study Stream",
          thumbnailUrl: "https://pwthor.live/logo.png",
          category: "Educational",
          headers: {
            'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36',
            'Referer': 'https://pwthor.live/study/batches',
            'Cookie': 'auth_token=$activeToken; key=$activeToken; token=$activeToken',
            'authorization': 'Bearer $activeToken',
          },
          message: "PWThor study stream ready",
        );
      } catch (e) {
        debugPrint("PWThor fast extraction note: $e");
      }
    }

    // 2c. Telegram Fast-Path (Instant 0ms stream + high-speed Telegram CDN thumbnail)
    if (isTelegramUrl(clean)) {

      try {
        final tgResult = await _extractTelegram(clean, forceRefresh: forceRefresh);
        if (tgResult != null && tgResult.success) {
          return tgResult;
        }
      } catch (e) {
        debugPrint("Client-side Telegram fast extraction note: $e");
      }
    }

    // 3. Hubstream Fast-Path (Instant client-side decryption)
    if (clean.contains('hubstream.art') || clean.contains('hubstream') || clean.contains('molop.art')) {
      try {
        final hubResult = await _extractHubstream(clean);
        if (hubResult != null && hubResult.success) {
          return hubResult;
        }
      } catch (e) {
        debugPrint("Client-side Hubstream extraction failed, falling back to Go backend: $e");
      }
    }

    // 3b. Pornhub: Fast-Path Go backend extraction first (200ms) with client-side fallback
    if (isPornhubUrl(clean)) {
      try {
        final backendResult = await BackendExtractorService.extract(clean, forceRefresh: forceRefresh).timeout(const Duration(seconds: 7));
        if (backendResult.success) {
          return _sanitizeExtractionResult(backendResult);
        }
      } catch (e) {
        debugPrint("Go backend Pornhub extraction failed, falling back to client: $e");
      }
      try {
        final phResult = await _extractPornhub(clean);
        if (phResult != null && phResult.success) {
          return phResult;
        }
      } catch (e) {
        debugPrint("Client-side Pornhub extraction failed: $e");
      }
    }

    // 3b-2. xHamster: Fast-Path Go backend extraction first with mirror-racing client-side fallback
    if (isXHamsterUrl(clean)) {
      try {
        final backendResult = await BackendExtractorService.extract(clean, forceRefresh: forceRefresh).timeout(const Duration(seconds: 7));
        if (backendResult.success) {
          return _sanitizeExtractionResult(backendResult);
        }
      } catch (e) {
        debugPrint("Go backend xHamster extraction failed, falling back to client: $e");
      }
      try {
        final xhDetail = await XHamsterService.instance.fetchVideoDetail(
          XHamsterVideoItem(id: '', title: '', url: clean, posterUrl: ''),
        );
        if (xhDetail != null && xhDetail.hasDirectStream) {
          return ExtractionResult(
            success: true,
            extractedMp4Url: xhDetail.streamUrl,
            title: xhDetail.video.title,
            thumbnailUrl: xhDetail.video.posterUrl,
            duration: xhDetail.duration,
            qualities: xhDetail.qualities.isNotEmpty ? xhDetail.qualities : null,
            headers: {
              'Referer': 'https://xhwide.com/',
              'Cookie': 'platform=pc; ageVerified=1;',
            },
            needsProxy: false,
            message: 'xHamster video extracted successfully 🚀',
          );
        }
      } catch (e) {
        debugPrint("Client-side xHamster extraction failed: $e");
      }
    }

    // 3b-3. PimpBunny: Go server extract + same-host relay, raced against the
    // device-side scrape.
    // PimpBunny's `v-acctoken` is bound to the IP that fetched the watch page, so
    // the only reliable fallback is "same host extracts AND streams" (the relay).
    // The watch page itself is also slow (10-40s cold), so both strategies run
    // in parallel and the first playable answer wins instead of waiting for the
    // Go server to time out before trying the device scrape.
    if (isPimpbunnyUrl(clean)) {
      final raced = await _racePimpbunnyExtractions(
        clean,
        forceRefresh: forceRefresh,
      );
      if (raced != null && raced.success) {
        return _sanitizeExtractionResult(raced);
      }
    }

    // 3c. IndianSexStories / KVS Fast-Path (Client-side HTML scraping via Edge Proxy)
    if (isIndianSexStoriesUrl(clean)) {
      try {
        final issResult = await _extractIndianSexStories(clean);
        if (issResult != null && issResult.success) {
          return issResult;
        }
      } catch (e) {
        debugPrint("Client-side IndianSexStories extraction failed, falling back to Go backend: $e");
      }
    }

    // 3d. Eporner Fast-Path (Direct IP bypass for DNS sinkhole + reverse engineered hash XHR)
    if (isEpornerUrl(clean)) {
      try {
        final epResult = await _extractEporner(clean);
        if (epResult != null && epResult.success) {
          return epResult;
        }
      } catch (e) {
        debugPrint("Client-side Eporner extraction failed, falling back to Go backend: $e");
      }
    }

    // 3d-2. PixelDrain Fast-Path (Direct video or landing page)
    if (isPixeldrainUrl(clean)) {
      try {
        final pxlResult = await _extractPixeldrainDirect(clean);
        if (pxlResult != null && pxlResult.success) {
          return pxlResult;
        }
      } catch (e) {
        debugPrint("PixelDrain direct extraction note: $e");
      }
    }

    // 3e. HubDrive / HubCloud / GDFlix / Gamerxyt Fast-Path (Go backend fast extractor + client-side fallback)
    if (isHubDriveUrl(clean)) {
      try {
        final backendResult = await BackendExtractorService.extract(clean, forceRefresh: forceRefresh).timeout(const Duration(seconds: 15));
        final playUrl = backendResult.extractedMp4Url?.toLowerCase() ?? '';
        final isBogusMedia = playUrl.isEmpty ||
            playUrl.endsWith('.css') ||
            playUrl.endsWith('.js') ||
            playUrl.endsWith('.png') ||
            playUrl.endsWith('.jpg') ||
            playUrl.contains('jsdelivr.net') ||
            playUrl.contains('bootstrap');
        if (backendResult.success && !isBogusMedia) {
          return _sanitizeExtractionResult(backendResult);
        }
        if (isBogusMedia) {
          debugPrint("Go backend returned non-media URL ($playUrl), falling back to client-side HubDrive extractor.");
        }
      } catch (e) {
        debugPrint("Go backend HubDrive extraction failed, falling back to client: $e");
      }
      try {
        final hubDriveResult = await _extractHubDrive(clean);
        if (hubDriveResult != null && hubDriveResult.success) {
          return hubDriveResult;
        }
      } catch (e) {
        debugPrint("Client-side HubDrive extraction failed: $e");
      }
    }

    if (forceDirectOnly) {
      return ExtractionResult(success: false, message: "Direct media not found");
    }

    // 4. Delegate to High-Performance Go Backend Engine
    try {
      final backendResult = await BackendExtractorService.extract(clean, forceRefresh: forceRefresh);
      if (backendResult.success) {
        if (backendResult.thumbnailUrl == null || backendResult.thumbnailUrl!.isEmpty) {
          final extraMeta = await WebpageMetadataService.extractMetadata(clean);
          if (extraMeta != null && extraMeta.thumbnailUrl != null && extraMeta.thumbnailUrl!.isNotEmpty) {
            return _sanitizeExtractionResult(backendResult.copyWith(
              thumbnailUrl: extraMeta.thumbnailUrl,
              title: (backendResult.title == null || backendResult.title!.isEmpty || backendResult.title == "Video Item")
                  ? extraMeta.title
                  : backendResult.title,
            ));
          }
        }
        return _sanitizeExtractionResult(backendResult);
      }
    } catch (e) {
      debugPrint("Go Backend extraction error: $e");
    }

    // 4b. Universal Server Fallback (Deep multi-layer sniffer for any generic/unmatched domain)
    try {
      final universalResult = await BackendExtractorService.extractUniversal(clean, forceRefresh: forceRefresh);
      if (universalResult.success) {
        if (universalResult.thumbnailUrl == null || universalResult.thumbnailUrl!.isEmpty) {
          final extraMeta = await WebpageMetadataService.extractMetadata(clean);
          if (extraMeta != null && extraMeta.thumbnailUrl != null && extraMeta.thumbnailUrl!.isNotEmpty) {
            return _sanitizeExtractionResult(universalResult.copyWith(
              thumbnailUrl: extraMeta.thumbnailUrl,
              title: (universalResult.title == null || universalResult.title!.isEmpty || universalResult.title == "Video Item")
                  ? extraMeta.title
                  : universalResult.title,
            ));
          }
        }
        return _sanitizeExtractionResult(universalResult);
      }
    } catch (e) {
      debugPrint("Go Backend Universal extraction error: $e");
    }

    // 4c. Fallback: Generic KVS Flashvars check if Go backend failed
    try {
      final kvsResult = await _extractKvsVideo(clean);
      if (kvsResult != null && kvsResult.success) {
        return kvsResult;
      }
    } catch (_) {}

    // 4d. Client-side Universal Webpage / OpenGraph / Schema.org metadata extractor
    try {
      final pageMeta = await WebpageMetadataService.extractMetadata(clean);
      if (pageMeta != null) {
        return pageMeta.copyWith(
          category: detectCategory(clean, pageMeta.title ?? ''),
        );
      }
    } catch (e) {
      debugPrint("Universal webpage metadata fallback error: $e");
    }

    // 5. Graceful Fallback if backend and webpage are temporarily unreachable
    return ExtractionResult(
      success: false,
      title: extractTitleFromUrl(clean),
      thumbnailUrl: getYouTubeThumbnail(clean),
      message: "Could not extract stream. Tap to open in Web Player.",
    );
  }

  /// Client-side direct AES-CBC extractor for Hubstream / Molop video players
  static Future<ExtractionResult?> _extractHubstream(String cleanUrl) async {
    String? videoId;
    if (cleanUrl.contains('#')) {
      final parts = cleanUrl.split('#');
      if (parts.length > 1) {
        var hash = parts[1];
        if (hash.contains('&')) hash = hash.split('&')[0];
        videoId = hash.trim();
      }
    }
    if (videoId == null || videoId.isEmpty) {
      final match = RegExp(r'(?:/|id=)([a-zA-Z0-9_-]{4,20})').firstMatch(cleanUrl);
      if (match != null) videoId = match.group(1);
    }
    if (videoId == null || videoId.isEmpty) return null;

    final base = cleanUrl.contains('://')
        ? "${Uri.parse(cleanUrl).scheme}://${Uri.parse(cleanUrl).host}"
        : "https://hubstream.art";

    final apiUrl = Uri.parse("$base/api/v1/video?id=$videoId");
    final resp = await http.get(apiUrl, headers: {
      'User-Agent':
          'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36',
      'Referer': '$base/#$videoId',
      'Origin': base,
    }).timeout(const Duration(seconds: 15));

    if (resp.statusCode != 200) return null;

    final hexPayload = resp.body.trim();
    if (hexPayload.isEmpty || hexPayload.length % 2 != 0) return null;

    final bytes = Uint8List.fromList([
      for (int i = 0; i < hexPayload.length; i += 2)
        int.parse(hexPayload.substring(i, i + 2), radix: 16)
    ]);

    final key = enc.Key.fromUtf8("kiemtienmua911ca");
    final iv = enc.IV.fromUtf8("1234567890oiuytr");
    final encrypter = enc.Encrypter(enc.AES(key, mode: enc.AESMode.cbc));
    final decryptedStr = encrypter.decrypt(enc.Encrypted(bytes), iv: iv);

    final Map<String, dynamic> data = jsonDecode(decryptedStr);
    final title = data['title']?.toString().trim() ?? "Hubstream Video";
    final streamUrl = data['cfNative']?.toString().trim() ?? data['source']?.toString().trim();
    if (streamUrl == null || streamUrl.isEmpty) return null;

    String? thumb;
    if (data['poster'] != null && data['poster'].toString().isNotEmpty) {
      final p = data['poster'].toString().trim();
      thumb = p.startsWith('/') ? "$base$p" : p;
    }

    return ExtractionResult(
      success: true,
      extractedMp4Url: streamUrl,
      title: title,
      thumbnailUrl: thumb,
      category: "Entertainment",
      headers: {
        'Referer': '$base/',
        'Origin': base,
      },
      message: "Hubstream video extracted successfully!",
    );
  }

  /// Check if the URL belongs to Pornhub network
  static bool isPornhubUrl(String url) {
    final lower = url.toLowerCase();
    return lower.contains('pornhub.com') ||
        lower.contains('pornhub.org') ||
        lower.contains('pornhubpremium.com');
  }

  /// Check if the URL belongs to xHamster network
  static bool isXHamsterUrl(String url) {
    final lower = url.toLowerCase();
    return lower.contains('xhamster') ||
        lower.contains('xhcdn.com') ||
        lower.contains('xhpingcdn.com') ||
        lower.contains('xhwide.com') ||
        lower.contains('xhopen.com') ||
        lower.contains('xhamster2.desi') ||
        lower.contains('xhamster.gold') ||
        lower.contains('xhamster.pet');
  }

  /// Check if the URL belongs to PimpBunny network
  static bool isPimpbunnyUrl(String url) {
    final lower = url.toLowerCase();
    return lower.contains('pimpbunny.com') || lower.contains('pimpbunny');
  }

  /// Client-side direct extractor for Pornhub videos via edge worker proxy
  static Future<ExtractionResult?> _extractPornhub(String rawUrl) async {
    try {
      String clean = cleanUrl(rawUrl);
      for (final alias in ['pornhub.org', 'pornhubpremium.com']) {
        clean = clean.replaceAll(alias, 'pornhub.com');
      }
      if (clean.contains('://pornhub.com')) {
        clean = clean.replaceFirst('://pornhub.com', '://www.pornhub.com');
      }

      final fetchUrl = '${AppConstants.cfWorkerProxyBase}${Uri.encodeComponent(clean)}&referer=${Uri.encodeComponent('https://www.pornhub.com/')}';

      final resp = await http.get(Uri.parse(fetchUrl), headers: {
        'User-Agent':
            'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36',
        'Cookie':
            'platform=pc; ageVerified=1; age_verified=1; disclaimer=1; IS_MOBILE=0; cookiesBannerSeen=1; hasVisited=1; accessAgeDisclaimerPH=1; RTA=1; accessPH=1;',
        'Referer': 'https://www.pornhub.com/',
      }).timeout(const Duration(seconds: 7));

      if (resp.statusCode != 200 || resp.body.isEmpty) return null;

      final html = resp.body;
      final flashRe = RegExp(r'var\s+flashvars_\d+\s*=\s*(\{.*?\});', dotAll: true);
      final match = flashRe.firstMatch(html);
      if (match == null || match.group(1) == null) return null;

      final rawJson = match.group(1)!.replaceAll(r'\/', '/');
      final Map<String, dynamic> fv = jsonDecode(rawJson);

      final title = fv['video_title']?.toString().trim() ?? 'Pornhub Video';
      String? thumb = fv['poster_url']?.toString().trim() ?? fv['image_url']?.toString().trim();
      if (thumb != null && thumb.isNotEmpty) {
        thumb = cleanUrl(thumb).replaceAll('&amp;', '&');
        if ((thumb.contains('phncdn.com') || thumb.contains('pornhub.com')) &&
            !thumb.contains('workers.dev') &&
            !thumb.contains('surify.online')) {
          thumb = '${AppConstants.cfWorkerProxyBase}${Uri.encodeComponent(thumb)}&referer=${Uri.encodeComponent('https://www.pornhub.com/')}';
        }
      }

      String? duration;
      if (fv['video_duration'] != null) {
        duration = fv['video_duration'].toString();
      }

      final mediaDefs = fv['mediaDefinitions'] as List<dynamic>? ?? [];

      // Collect HLS and MP4 streams separately.
      final Map<String, String> mp4Qualities = {};
      final Map<String, String> hlsQualities = {};
      String? anyMp4Url;
      String? anyHlsUrl;

      for (final def in mediaDefs) {
        if (def is! Map) continue;
        String vUrl = def['videoUrl']?.toString().trim() ?? '';
        final q = def['quality']?.toString().trim() ?? '';
        final fmt = def['format']?.toString().toLowerCase().trim() ?? '';
        if (vUrl.isEmpty) continue;

        // Clean and unescape video URL
        vUrl = cleanUrl(vUrl)
            .replaceAll(r'\/', '/')
            .replaceAll('&amp;', '&')
            .replaceAll('&amp%3B', '&')
            .replaceAll('&amp%3b', '&');

        // Auto-fix defunct Pornhub CDN hostnames (hv-h → ev-h)
        if (vUrl.contains('hv-h.phncdn.com') || vUrl.contains('://hv-')) {
          vUrl = vUrl.replaceAll('hv-h.phncdn.com', 'ev-h.phncdn.com').replaceAll('://hv-', '://ev-');
        }

        final proxiedUrl = (vUrl.contains('workers.dev') || vUrl.contains('surify.online'))
            ? vUrl
            : '${AppConstants.cfWorkerProxyBase}${Uri.encodeComponent(vUrl)}&referer=${Uri.encodeComponent('https://www.pornhub.com/')}';

        if (fmt == 'hls' || vUrl.contains('.m3u8')) {
          anyHlsUrl ??= proxiedUrl;
          if (q.isNotEmpty && q != '[]') {
            hlsQualities['HLS ${q}p'] = proxiedUrl;
          }
        } else {
          anyMp4Url ??= proxiedUrl;
          if (q.isNotEmpty && q != '[]') {
            mp4Qualities['${q}p'] = proxiedUrl;
          }
        }
      }

      // Select best playable stream (HLS or MP4)
      String? bestStreamUrl = hlsQualities['HLS 720p'] ??
          hlsQualities['HLS 480p'] ??
          hlsQualities['HLS 1080p'] ??
          anyHlsUrl ??
          mp4Qualities['720p'] ??
          mp4Qualities['480p'] ??
          mp4Qualities['1080p'] ??
          anyMp4Url;

      // Build unified quality map
      final Map<String, String> qualities = {
        ...hlsQualities,
        ...mp4Qualities,
      };

      if (bestStreamUrl == null || bestStreamUrl.isEmpty) return null;

      return ExtractionResult(
        success: true,
        extractedMp4Url: bestStreamUrl,
        title: title,
        thumbnailUrl: thumb,
        category: '18+ / Adult',
        duration: duration,
        qualities: qualities.isNotEmpty ? qualities : null,
        headers: {
          'Referer': 'https://www.pornhub.com/',
          'Origin': 'https://www.pornhub.com',
          'Cookie': 'platform=pc; ageVerified=1; age_verified=1; disclaimer=1; IS_MOBILE=0',
        },
        needsProxy: false,
        message: 'Pornhub video extracted successfully 🚀',
      );
    } catch (e) {
      debugPrint('Client-side Pornhub extraction error: $e');
      return null;
    }
  }

  /// Converts any AV1 codec streams to standard H.264, normalizes defunct phncdn hostnames,
  /// and wraps direct CDN streams in the Edge Worker proxy for zero-block streaming.
  static ExtractionResult _sanitizeExtractionResult(ExtractionResult res) {
    final workerBase = AppConstants.cfWorkerProxyBase;
    String? mp4 = res.extractedMp4Url;
    if (mp4 != null) {
      while (mp4!.contains('/api/proxy?url=') || mp4.contains('/proxy?url=')) {
        try {
          final uri = Uri.parse(mp4);
          final inner = uri.queryParameters['url'];
          if (inner != null && inner.isNotEmpty && inner != mp4) {
            mp4 = inner.trim();
          } else {
            break;
          }
        } catch (_) {
          break;
        }
      }
      mp4 = cleanUrl(mp4!)
          .replaceAll('&amp;', '&')
          .replaceAll('&amp%3B', '&')
          .replaceAll('&amp%3b', '&');
      if (mp4.contains('_TPL_.')) {
        mp4 = mp4.replaceAll('_TPL_.', '720p.');
      }
      if (mp4.contains('.av1.')) {
        mp4 = mp4.replaceAll('.av1.', '.h264.');
      }
      if (mp4.contains('hv-h.phncdn.com') || mp4.contains('://hv-')) {
        mp4 = mp4.replaceAll('hv-h.phncdn.com', 'ev-h.phncdn.com').replaceAll('://hv-', '://ev-');
      }
      if ((mp4.contains('phncdn.com') || mp4.contains('pornhub.com')) &&
          !mp4.contains('workers.dev') &&
          !mp4.contains('surify.online')) {
        mp4 = '$workerBase${Uri.encodeComponent(mp4)}&referer=${Uri.encodeComponent("https://www.pornhub.com/")}';
      } else if ((mp4.contains('xhcdn.com') ||
              mp4.contains('xhpingcdn.com') ||
              mp4.contains('xhamster') ||
              mp4.contains('xhwide')) &&
          !mp4.contains('workers.dev') &&
          !mp4.contains('surify.online')) {
        mp4 = '$workerBase${Uri.encodeComponent(mp4)}&referer=${Uri.encodeComponent("https://xhwide.com/")}';
      }
    }
    Map<String, String>? q = res.qualities;
    if (q != null) {
      q = q.map((k, v) {
        String fixed = v;
        while (fixed.contains('/api/proxy?url=') || fixed.contains('/proxy?url=')) {
          try {
            final uri = Uri.parse(fixed);
            final inner = uri.queryParameters['url'];
            if (inner != null && inner.isNotEmpty && inner != fixed) {
              fixed = inner.trim();
            } else {
              break;
            }
          } catch (_) {
            break;
          }
        }
        fixed = cleanUrl(fixed)
            .replaceAll('&amp;', '&')
            .replaceAll('&amp%3B', '&')
            .replaceAll('&amp%3b', '&');
        if (fixed.contains('_TPL_.')) {
          fixed = fixed.replaceAll('_TPL_.', '$k.');
        }
        if (fixed.contains('.av1.')) {
          fixed = fixed.replaceAll('.av1.', '.h264.');
        }
        if (fixed.contains('hv-h.phncdn.com') || fixed.contains('://hv-')) {
          fixed = fixed.replaceAll('hv-h.phncdn.com', 'ev-h.phncdn.com').replaceAll('://hv-', '://ev-');
        }
        if ((fixed.contains('phncdn.com') || fixed.contains('pornhub.com')) &&
            !fixed.contains('workers.dev') &&
            !fixed.contains('surify.online')) {
          fixed = '$workerBase${Uri.encodeComponent(fixed)}&referer=${Uri.encodeComponent("https://www.pornhub.com/")}';
        } else if ((fixed.contains('xhcdn.com') ||
                fixed.contains('xhpingcdn.com') ||
                fixed.contains('xhamster') ||
                fixed.contains('xhwide')) &&
            !fixed.contains('workers.dev') &&
            !fixed.contains('surify.online')) {
          fixed = '$workerBase${Uri.encodeComponent(fixed)}&referer=${Uri.encodeComponent("https://xhwide.com/")}';
        }
        return MapEntry(k, fixed);
      });
    }
    return res.copyWith(
      extractedMp4Url: mp4,
      qualities: q,
    );
  }

  /// Check if the URL belongs to PimpBunny
  static bool isPimpBunnyUrl(String url) {
    final lower = url.toLowerCase();
    return lower.contains('pimpbunny.com') || lower.contains('pimpbunny');
  }

  /// Races the Go server extraction (direct URL + same-host relay) against the
  /// device-side watch-page scrape. Whichever produces a playable URL first wins,
  /// so a slow/cold Go backend can never block playback and a device-side scrape
  /// that fails (ISP block, Cloudflare challenge, ...) can never disable it.
  static Future<ExtractionResult?> _racePimpbunnyExtractions(
    String url, {
    bool forceRefresh = false,
  }) async {
    // 1. Direct client-side scrape: generates IP-matched token directly on device (<1.5s)
    try {
      final direct = await _extractPimpBunny(url);
      if (direct != null &&
          direct.success &&
          direct.hasDirectStream &&
          !direct.extractedMp4Url!.contains('upgrade=true') &&
          !direct.extractedMp4Url!.contains('/upgrade/')) {
        return direct;
      }
    } catch (e) {
      debugPrint("Direct client PimpBunny extraction note: $e");
    }

    // 2. Race client retry with Go backend relay as fallback
    final completer = Completer<ExtractionResult?>();
    var pending = 2;

    void finish(ExtractionResult? result) {
      if (completer.isCompleted) return;
      if (result != null &&
          result.success &&
          (result.hasDirectStream || result.hasRelayStream)) {
        final stream = result.extractedMp4Url ?? '';
        if (!stream.contains('upgrade=true') && !stream.contains('/upgrade/')) {
          completer.complete(result);
          return;
        }
      }
      pending--;
      if (pending <= 0 && !completer.isCompleted) completer.complete(null);
    }

    BackendExtractorService.extractPimpBunnyRelay(
      url,
      forceRefresh: forceRefresh,
    ).then((res) => finish(_preferPimpbunnyRelay(res))).catchError((Object e) {
      debugPrint("Go PimpBunny relay extraction failed: $e");
      finish(null);
      return null;
    });

    _extractPimpBunny(url).then((res) => finish(res)).catchError((Object e) {
      debugPrint("Client-side PimpBunny extraction failed: $e");
      finish(null);
      return null;
    });

    return completer.future.timeout(
      const Duration(seconds: 25),
      onTimeout: () => null,
    );
  }

  /// PimpBunny CDN tokens are IP-bound: a URL minted by the Go server is almost
  /// always rejected (HTTP 403) when the device requests it. When the server
  /// supplies a same-host relay, play the relay instead of the dead direct URL
  /// and use the relay quality map so the quality picker works too.
  static ExtractionResult _preferPimpbunnyRelay(ExtractionResult res) {
    if (!res.success) return res;
    final relay = res.relayUrl;
    var direct = res.extractedMp4Url;
    if (direct != null &&
        (direct.contains('upgrade=true') || direct.contains('/upgrade/'))) {
      direct = null;
    }
    final effectiveStream = (direct != null &&
            direct.isNotEmpty &&
            !direct.contains('/api/pb-stream'))
        ? direct
        : (relay != null && relay.isNotEmpty ? relay : (direct ?? ''));

    final qualities = <String, String>{};
    if (res.qualities != null && res.qualities!.isNotEmpty) {
      res.qualities!.forEach((k, v) {
        if (!v.contains('upgrade=true') && !v.contains('/upgrade/')) {
          qualities[k] = v;
        }
      });
    }
    if (qualities.isEmpty && res.relayQualities != null && res.relayQualities!.isNotEmpty) {
      qualities.addAll(res.relayQualities!);
    } else if (qualities.isEmpty && relay != null && relay.isNotEmpty) {
      qualities['HD (Relay)'] = relay;
    }

    return ExtractionResult(
      success: true,
      extractedMp4Url: effectiveStream,
      qualities: qualities,
      title: res.title,
      thumbnailUrl: res.thumbnailUrl,
      category: res.category,
      duration: res.duration,
      headers: res.headers ?? {
        'Referer': 'https://pimpbunny.com/',
        'Origin': 'https://pimpbunny.com',
        'User-Agent':
            'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36',
      },
      needsProxy: false,
      relayUrl: relay,
      relayQualities: res.relayQualities,
      message: res.message,
    );
  }

  /// Client-side high-performance extractor for PimpBunny videos
  static Future<ExtractionResult?> _extractPimpBunny(String rawUrl) async {
    try {
      final clean = cleanUrl(rawUrl);
      final uri = Uri.tryParse(clean);
      if (uri == null) return null;

      final host = uri.host.isNotEmpty ? uri.host : 'pimpbunny.com';
      final siteReferer = 'https://$host/';

      String? html;

      // 1. Direct fetch (sub-second high-speed client-side extraction).
      //    PimpBunny's watch pages are intermittently slow (up to ~40s), so the
      //    download is attempted twice before falling back to the relay.
      for (var attempt = 0; attempt < 2 && html == null; attempt++) {
        try {
          final res = await http.get(Uri.parse(clean), headers: {
            'User-Agent':
                'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36',
            'Accept': 'text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8',
            'Accept-Language': 'en-US,en;q=0.9',
            'Referer': siteReferer,
          }).timeout(const Duration(seconds: 30));

          if (res.statusCode == 200 &&
              res.body.isNotEmpty &&
              res.body.contains('video_url')) {
            html = res.body;
          }
        } catch (e) {
          debugPrint("Direct PimpBunny fetch note (attempt ${attempt + 1}): $e");
        }
      }

      // 2. NOTE: deliberately no Cloudflare Worker / server-side HTML fallback here.
      // A token minted from another IP (Cloudflare edge, Render, ...) is rejected
      // by PimpBunny's CDN with HTTP 403 for the device, so fetching the page
      // through a proxy only produces a *dead* stream URL. The device must mint
      // its own token, or the server must extract AND relay (see
      // BackendExtractorService.extractPimpBunnyRelay / `/api/pb-stream`).

      if (html == null || html.isEmpty) return null;

      // 3. Extract Video Qualities & Stream URLs
      final Map<String, String> qualities = {};

      void addStream(String? rawStreamUrl, String? label) {
        if (rawStreamUrl == null || rawStreamUrl.trim().isEmpty) return;
        var sUrl = rawStreamUrl.replaceAll(r'\/', '/').replaceAll('&amp;', '&').trim();
        if (sUrl.startsWith('//')) {
          sUrl = 'https:$sUrl';
        }
        // Skip upgrade landing page
        if (sUrl.contains('upgrade=true') || sUrl.contains('/upgrade/')) return;
        final l = (label != null && label.trim().isNotEmpty) ? label.trim() : 'Default';
        qualities[l] = sUrl;
      }

      final fvVideoUrl = RegExp(r"video_url\s*:\s*['\x22]([^'\x22]+)['\x22]").firstMatch(html);
      final fvVideoUrlText = RegExp(r"video_url_text\s*:\s*['\x22]([^'\x22]+)['\x22]").firstMatch(html);
      if (fvVideoUrl != null && fvVideoUrl.group(1) != null) {
        addStream(fvVideoUrl.group(1), fvVideoUrlText?.group(1) ?? '360p');
      }

      for (int i = 1; i <= 8; i++) {
        final altKey = i == 1 ? 'video_alt_url' : 'video_alt_url$i';
        final altTextKey = i == 1 ? 'video_alt_url_text' : 'video_alt_url${i}_text';
        final altMatch = RegExp('$altKey\\s*:\\s*[\'\\x22]([^\'\\x22]+)[\'\\x22]').firstMatch(html);
        final altTextMatch = RegExp('$altTextKey\\s*:\\s*[\'\\x22]([^\'\\x22]+)[\'\\x22]').firstMatch(html);
        if (altMatch != null && altMatch.group(1) != null) {
          final fallbackLabel = i == 1 ? '480p' : (i == 2 ? '720p' : (i == 3 ? '1080p' : 'Quality $i'));
          addStream(altMatch.group(1), altTextMatch?.group(1) ?? fallbackLabel);
        }
      }

      // Regex fallback for direct file streams in HTML
      if (qualities.isEmpty) {
        final directFileMatches = RegExp(r'''https?://[^'"\s<>]*/get_file/[^'"\s<>]+''').allMatches(html);
        for (final m in directFileMatches) {
          final u = m.group(0)!;
          if (u.contains('.mp4')) {
            String qLabel = 'Default';
            if (u.contains('_1080p')) {
              qLabel = '1080p';
            } else if (u.contains('_720p')) {
              qLabel = '720p';
            } else if (u.contains('_480p')) {
              qLabel = '480p';
            } else if (u.contains('_360p')) {
              qLabel = '360p';
            }
            qualities[qLabel] = u;
          }
        }
      }

      if (qualities.isEmpty) return null;

      // Select highest preferred quality as primary stream
      String? primaryStream;
      for (final pref in ['1080p', '1080p HD', '720p', '720p HD', '480p', '360p', 'Default']) {
        if (qualities.containsKey(pref)) {
          primaryStream = qualities[pref];
          break;
        }
      }
      primaryStream ??= qualities.values.firstWhere(
        (u) => !u.contains('upgrade=true') && !u.contains('/upgrade/'),
        orElse: () => qualities.values.isNotEmpty ? qualities.values.last : '',
      );

      // 4. Extract Title
      String title = extractTitleFromUrl(clean);
      final fvTitle = RegExp(r"video_title\s*:\s*['\x22]((?:[^'\x22\\]|\\.)*)['\x22]").firstMatch(html);
      final ogTitle = RegExp(
        r'<meta\s+property=["\x27]og:title["\x27]\s+content=["\x27]([^"\x27]+)["\x27]',
        caseSensitive: false,
      ).firstMatch(html);
      final tMatch = RegExp(r'<title>(.*?)</title>', caseSensitive: false).firstMatch(html);

      if (fvTitle != null && fvTitle.group(1) != null && fvTitle.group(1)!.trim().isNotEmpty) {
        title = _unescapeHtml(fvTitle.group(1)!.replaceAll(r"\'", "'").replaceAll(r'\"', '"'));
      } else if (ogTitle != null && ogTitle.group(1) != null && ogTitle.group(1)!.trim().isNotEmpty) {
        title = _unescapeHtml(ogTitle.group(1)!);
      } else if (tMatch != null && tMatch.group(1) != null && tMatch.group(1)!.trim().isNotEmpty) {
        title = _unescapeHtml(tMatch.group(1)!);
      }
      title = title.replaceAll(RegExp(r'\s*[-|]\s*PimpBunny.*$', caseSensitive: false), '').trim();

      // 5. Extract Thumbnail
      String? thumb;
      final fvThumb = RegExp(r"preview_url\s*:\s*['\x22]([^'\x22]+)['\x22]").firstMatch(html);
      final ogThumb = RegExp(
        r'<meta\s+property=["\x27]og:image["\x27]\s+content=["\x27]([^"\x27]+)["\x27]',
        caseSensitive: false,
      ).firstMatch(html);
      final twitterThumb = RegExp(
        r'<meta\s+name=["\x27]twitter:image["\x27]\s+content=["\x27]([^"\x27]+)["\x27]',
        caseSensitive: false,
      ).firstMatch(html);

      if (fvThumb != null && fvThumb.group(1) != null) {
        thumb = fvThumb.group(1)!.trim();
      } else if (ogThumb != null && ogThumb.group(1) != null) {
        thumb = ogThumb.group(1)!.trim();
      } else if (twitterThumb != null && twitterThumb.group(1) != null) {
        thumb = twitterThumb.group(1)!.trim();
      }

      if (thumb != null && thumb.isNotEmpty) {
        thumb = thumb.replaceAll(r'\/', '/').trim();
        if (thumb.startsWith('//')) {
          thumb = 'https:$thumb';
        }
      }

      // 6. Extract Duration
      String? duration;
      final durMeta = RegExp(r'<meta\s+property=["\x27]video:duration["\x27]\s+content=["\x27](\d+)["\x27]', caseSensitive: false).firstMatch(html);
      if (durMeta != null && durMeta.group(1) != null) {
        final totalSecs = int.tryParse(durMeta.group(1)!) ?? 0;
        if (totalSecs > 0) {
          final m = totalSecs ~/ 60;
          final s = totalSecs % 60;
          duration = '$m:${s.toString().padLeft(2, '0')}';
        }
      }
      if (duration == null) {
        final fvCount = RegExp(r"timeline_screens_count\s*:\s*['\x22]?(\d+)['\x22]?").firstMatch(html);
        final fvInt = RegExp(r"timeline_screens_interval\s*:\s*['\x22]?(\d+)['\x22]?").firstMatch(html);
        if (fvCount != null && fvInt != null) {
          final count = int.tryParse(fvCount.group(1) ?? '0') ?? 0;
          final interval = int.tryParse(fvInt.group(1) ?? '0') ?? 0;
          final totalSecs = count * interval;
          if (totalSecs > 0) {
            final m = totalSecs ~/ 60;
            final s = totalSecs % 60;
            duration = '$m:${s.toString().padLeft(2, '0')}';
          }
        }
      }

      // 7. Resolve direct MP4 stream for instant playback (<400ms)
      // Follow the 302 redirect from /get_file/ to direct storage node (st*.pimpbunny.com)
      // so the player connects with zero redirects.
      String directStream = primaryStream;
      if (directStream.contains('/get_file/')) {
        try {
          final redirReq = http.Request('GET', Uri.parse(directStream))
            ..followRedirects = false
            ..headers.addAll({
              'User-Agent':
                  'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36',
              'Referer': 'https://pimpbunny.com/',
            });
          final streamed = await http.Client().send(redirReq).timeout(const Duration(seconds: 3));
          final loc = streamed.headers['location'];
          if (streamed.statusCode == 302 && loc != null && loc.isNotEmpty) {
            final oldTarget = directStream;
            directStream = loc;
            for (final entry in qualities.entries) {
              if (entry.value == oldTarget) {
                qualities[entry.key] = loc;
                break;
              }
            }
          }
        } catch (_) {}
      }

      // Pre-compute same-host relay URLs as fallback if device network encounters ISP blocks
      final relayQualities = <String, String>{};
      for (final qKey in qualities.keys) {
        relayQualities[qKey] = BackendExtractorService.buildPimpBunnyRelayUrl(rawUrl, quality: qKey);
      }
      final String bestQualityLabel = qualities.containsKey('1080p')
          ? '1080p'
          : qualities.containsKey('720p')
              ? '720p'
              : (qualities.isNotEmpty ? qualities.keys.first : '1080p');

      final String relayPrimary = BackendExtractorService.buildPimpBunnyRelayUrl(
        rawUrl,
        quality: bestQualityLabel,
      );

      return ExtractionResult(
        success: true,
        extractedMp4Url: directStream.isNotEmpty ? directStream : relayPrimary,
        title: title,
        thumbnailUrl: thumb,
        category: '18+ / Adult',
        duration: duration,
        qualities: qualities,
        headers: {
          'Referer': 'https://pimpbunny.com/',
          'Origin': 'https://pimpbunny.com',
          'User-Agent':
              'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36',
        },
        needsProxy: false,
        relayUrl: relayPrimary,
        relayQualities: relayQualities,
        message: 'PimpBunny video extracted successfully 🚀',
      );
    } catch (e) {
      debugPrint('Client-side PimpBunny extraction error: $e');
      return null;
    }
  }

  /// Check if the URL belongs to IndianSexStories or its mirror network
  static bool isIndianSexStoriesUrl(String url) {
    final lower = url.toLowerCase();
    return lower.contains('indiansexstories') ||
        lower.contains('indiansexstories3.com') ||
        lower.contains('indiansexstories.net');
  }

  /// Unescapes common HTML entities and cleans video titles
  static String _unescapeHtml(String input) {
    return input
        .replaceAll('&amp;', '&')
        .replaceAll('&quot;', '"')
        .replaceAll('&#039;', "'")
        .replaceAll('&apos;', "'")
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&#8217;', "'")
        .replaceAll('&#8216;', "'")
        .replaceAll('&#8220;', '"')
        .replaceAll('&#8221;', '"')
        .replaceAll('\uFFFD', "'")
        .replaceAll('\u200b', '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  /// Client-side extractor for IndianSexStories and KVS-based video pages
  static Future<ExtractionResult?> _extractIndianSexStories(String rawUrl) async {
    return _extractKvsVideo(rawUrl, defaultCategory: '18+ / Adult');
  }

  /// Generic KVS (Kernel Video Sharing) HTML/Flashvars extractor
  static Future<ExtractionResult?> _extractKvsVideo(
    String rawUrl, {
    String defaultCategory = '18+ / Adult',
  }) async {
    try {
      final clean = cleanUrl(rawUrl);
      final uri = Uri.tryParse(clean);
      if (uri == null) return null;

      final host = uri.host;
      final siteReferer = 'https://$host/';

      final fetchUrl =
          '${AppConstants.cfWorkerProxyBase}${Uri.encodeComponent(clean)}&referer=${Uri.encodeComponent(siteReferer)}';

      final resp = await http.get(Uri.parse(fetchUrl), headers: {
        'User-Agent':
            'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36',
      }).timeout(const Duration(seconds: 20));

      if (resp.statusCode != 200 || resp.body.isEmpty) return null;

      final html = resp.body;

      // Locate flashvars block or fallback to whole HTML
      final fvMatch = RegExp(r'var\s+[a-zA-Z0-9_$]+\s*=\s*(\{[^;]*video_url[^;]*\});', dotAll: true).firstMatch(html) ??
          RegExp(r'var\s+flashvars\s*=\s*(\{.*?\});', dotAll: true).firstMatch(html);
      final String fvContent = fvMatch?.group(1) ?? html;

      // 1. Extract Video URLs & Qualities
      final Map<String, String> qualities = {};
      String? mainVideoUrl;

      final fvVideoUrl = RegExp(r"video_url\s*:\s*['\x22]([^'\x22]+)['\x22]").firstMatch(fvContent);
      final fvVideoUrlText = RegExp(r"video_url_text\s*:\s*['\x22]([^'\x22]+)['\x22]").firstMatch(fvContent);

      if (fvVideoUrl != null && fvVideoUrl.group(1) != null) {
        mainVideoUrl = fvVideoUrl.group(1)!.replaceAll(r'\/', '/').replaceAll('&amp;', '&').trim();
        if (mainVideoUrl.startsWith('//')) {
          mainVideoUrl = 'https:$mainVideoUrl';
        }
        final label = fvVideoUrlText?.group(1)?.trim() ?? '720p HD';
        final proxied =
            '${AppConstants.cfWorkerProxyBase}${Uri.encodeComponent(mainVideoUrl)}&referer=${Uri.encodeComponent(siteReferer)}';
        qualities[label] = proxied;
      }

      // Check alt qualities (video_alt_url, video_alt_url2, etc.)
      for (int i = 1; i <= 5; i++) {
        final altKey = i == 1 ? 'video_alt_url' : 'video_alt_url$i';
        final altTextKey = i == 1 ? 'video_alt_url_text' : 'video_alt_url${i}_text';
        final altMatch = RegExp('$altKey\\s*:\\s*[\'\\x22]([^\'\\x22]+)[\'\\x22]').firstMatch(fvContent);
        final altTextMatch = RegExp('$altTextKey\\s*:\\s*[\'\\x22]([^\'\\x22]+)[\'\\x22]').firstMatch(fvContent);
        if (altMatch != null && altMatch.group(1) != null) {
          var altUrl = altMatch.group(1)!.replaceAll(r'\/', '/').replaceAll('&amp;', '&').trim();
          if (altUrl.startsWith('//')) {
            altUrl = 'https:$altUrl';
          }
          final label = altTextMatch?.group(1)?.trim() ?? (i == 1 ? '480p' : (i == 2 ? '360p' : 'Quality $i'));
          final proxied =
              '${AppConstants.cfWorkerProxyBase}${Uri.encodeComponent(altUrl)}&referer=${Uri.encodeComponent(siteReferer)}';
          qualities[label] = proxied;
        }
      }

      // Fallback if no flashvars video_url: check schema.org contentUrl or og:video
      if (mainVideoUrl == null || mainVideoUrl.isEmpty) {
        final schemaMatch = RegExp(r'"contentUrl"\s*:\s*"([^"]+)"').firstMatch(html);
        if (schemaMatch != null && schemaMatch.group(1) != null) {
          mainVideoUrl = schemaMatch.group(1)!.replaceAll(r'\/', '/').replaceAll('&amp;', '&').trim();
          final proxied =
              '${AppConstants.cfWorkerProxyBase}${Uri.encodeComponent(mainVideoUrl)}&referer=${Uri.encodeComponent(siteReferer)}';
          qualities['Default'] = proxied;
        }
      }

      if (mainVideoUrl == null || mainVideoUrl.isEmpty) {
        final ogVideoMatch = RegExp(
          r'<meta\s+property=["\x27]og:video(?::secure_url)?["\x27]\s+content=["\x27]([^"\x27]+)["\x27]',
          caseSensitive: false,
        ).firstMatch(html);
        if (ogVideoMatch != null && ogVideoMatch.group(1) != null) {
          mainVideoUrl = ogVideoMatch.group(1)!.replaceAll(r'\/', '/').replaceAll('&amp;', '&').trim();
          final proxied =
              '${AppConstants.cfWorkerProxyBase}${Uri.encodeComponent(mainVideoUrl)}&referer=${Uri.encodeComponent(siteReferer)}';
          qualities['Default'] = proxied;
        }
      }

      if (mainVideoUrl == null || mainVideoUrl.isEmpty) return null;

      final primaryStream = qualities.values.first;

      // 2. Extract Title
      String title = extractTitleFromUrl(clean);
      final fvTitle = RegExp(r"video_title\s*:\s*['\x22]([^'\x22]+)['\x22]").firstMatch(fvContent);
      if (fvTitle != null && fvTitle.group(1) != null) {
        title = _unescapeHtml(fvTitle.group(1)!);
      } else {
        final ogTitle = RegExp(
          r'<meta\s+property=["\x27]og:title["\x27]\s+content=["\x27]([^"\x27]+)["\x27]',
          caseSensitive: false,
        ).firstMatch(html);
        if (ogTitle != null && ogTitle.group(1) != null) {
          title = _unescapeHtml(ogTitle.group(1)!);
        } else {
          final tMatch = RegExp(r'<title>(.*?)</title>', caseSensitive: false).firstMatch(html);
          if (tMatch != null && tMatch.group(1) != null) {
            title = _unescapeHtml(tMatch.group(1)!);
          }
        }
      }

      // 3. Extract Thumbnail
      String? thumb;
      final fvThumb = RegExp(r"preview_url\s*:\s*['\x22]([^'\x22]+)['\x22]").firstMatch(fvContent);
      final fvThumb1 = RegExp(r"preview_url1\s*:\s*['\x22]([^'\x22]+)['\x22]").firstMatch(fvContent);
      if (fvThumb != null && fvThumb.group(1) != null) {
        thumb = fvThumb.group(1)!.trim();
      } else if (fvThumb1 != null && fvThumb1.group(1) != null) {
        thumb = fvThumb1.group(1)!.trim();
      } else {
        final ogThumb = RegExp(
          r'<meta\s+property=["\x27]og:image["\x27]\s+content=["\x27]([^"\x27]+)["\x27]',
          caseSensitive: false,
        ).firstMatch(html);
        if (ogThumb != null && ogThumb.group(1) != null) {
          thumb = ogThumb.group(1)!.trim();
        }
      }

      if (thumb != null && thumb.isNotEmpty) {
        thumb = thumb.replaceAll(r'\/', '/').trim();
        if (thumb.startsWith('//')) {
          thumb = 'https:$thumb';
        }
        thumb =
            '${AppConstants.cfWorkerProxyBase}${Uri.encodeComponent(thumb)}&referer=${Uri.encodeComponent(siteReferer)}';
      }

      // 4. Extract Duration
      String? duration;
      final fvCount = RegExp(r"timeline_screens_count\s*:\s*['\x22]?(\d+)['\x22]?").firstMatch(fvContent);
      final fvInt = RegExp(r"timeline_screens_interval\s*:\s*['\x22]?(\d+)['\x22]?").firstMatch(fvContent);
      if (fvCount != null && fvInt != null) {
        final count = int.tryParse(fvCount.group(1) ?? '0') ?? 0;
        final interval = int.tryParse(fvInt.group(1) ?? '0') ?? 0;
        final totalSecs = count * interval;
        if (totalSecs > 0) {
          final m = totalSecs ~/ 60;
          final s = totalSecs % 60;
          duration = '$m:${s.toString().padLeft(2, '0')}';
        }
      }

      return ExtractionResult(
        success: true,
        extractedMp4Url: primaryStream,
        title: title,
        thumbnailUrl: thumb,
        category: defaultCategory,
        duration: duration,
        qualities: qualities.isNotEmpty ? qualities : null,
        headers: {
          'Referer': siteReferer,
          'Origin': 'https://$host',
        },
        needsProxy: false,
        message: 'Video extracted successfully 🚀',
      );
    } catch (e) {
      debugPrint('Client-side KVS/IndianSexStories extraction error: $e');
      return null;
    }
  }

  /// Check if the URL belongs to Eporner
  static bool isEpornerUrl(String url) {
    final lower = url.toLowerCase();
    return lower.contains('eporner.com') || lower.contains('eporner');
  }

  /// Client-side extractor for Eporner videos bypassing Indian ISP DNS sinkholes.
  static Future<ExtractionResult?> _extractEporner(String rawUrl) async {
    HttpClient? client;
    try {
      final clean = cleanUrl(rawUrl);
      final uri = Uri.tryParse(clean);
      if (uri == null) return null;

      // Extract video ID (e.g. video-JqZ0JHYlJuj, /embed/JqZ0JHYlJuj, /video/JqZ0JHYlJuj)
      final vidMatch = RegExp(r'(?:video-|embed/|video/)([a-zA-Z0-9]+)').firstMatch(clean);
      final vid = vidMatch?.group(1);

      // Known Eporner web server IPs to bypass Indian ISP DNS spoofing (sinkholing to 202.56.230.30)
      const epornerIps = [
        '94.75.220.1',
        '94.75.220.6',
        '94.75.220.10',
        '94.75.220.7',
        '94.75.220.9',
        '94.75.220.5',
        '94.75.220.2',
        '94.75.220.3',
      ];

      client = HttpClient();
      client.badCertificateCallback = (cert, host, port) => true;

      String? html;
      String workingIp = epornerIps[0];
      final path = uri.path.isNotEmpty ? uri.path : '/';

      for (final ip in epornerIps) {
        try {
          final reqUri = Uri(scheme: 'https', host: ip, port: 443, path: path);
          final req = await client.getUrl(reqUri).timeout(const Duration(seconds: 4));
          req.headers.set('Host', 'www.eporner.com');
          req.headers.set('User-Agent',
              'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36');
          req.headers.set('Accept', 'text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8');
          final resp = await req.close().timeout(const Duration(seconds: 5));
          if (resp.statusCode == 200) {
            html = await resp.transform(utf8.decoder).join();
            workingIp = ip;
            break;
          }
        } catch (_) {}
      }

      if (html == null || html.isEmpty) {
        client.close();
        return null;
      }

      // 1. Extract Title
      String title = extractTitleFromUrl(clean);
      final ogTitle = RegExp(
        r'<meta\s+property=["\x27]og:title["\x27]\s+content=["\x27]([^"\x27]+)["\x27]',
        caseSensitive: false,
      ).firstMatch(html);
      final tMatch = RegExp(r'<title>(.*?)</title>', caseSensitive: false).firstMatch(html);
      if (ogTitle != null && ogTitle.group(1) != null) {
        title = _unescapeHtml(ogTitle.group(1)!);
      } else if (tMatch != null && tMatch.group(1) != null) {
        title = _unescapeHtml(tMatch.group(1)!.replaceAll('- EPORNER', '').trim());
      }

      // 2. Extract Duration
      String? duration;
      final durMatch = RegExp(r'Duration:\s*(\d+:\d+)', caseSensitive: false).firstMatch(html);
      final metaDur = RegExp(
        r'<meta\s+property=["\x27]video:duration["\x27]\s+content=["\x27](\d+)["\x27]',
        caseSensitive: false,
      ).firstMatch(html);
      if (durMatch != null) {
        duration = durMatch.group(1);
      } else if (metaDur != null && metaDur.group(1) != null) {
        final totalSecs = int.tryParse(metaDur.group(1)!) ?? 0;
        if (totalSecs > 0) {
          final m = totalSecs ~/ 60;
          final s = totalSecs % 60;
          duration = '$m:${s.toString().padLeft(2, '0')}';
        }
      }

      // 3. Extract Thumbnail
      String? thumb;
      const siteReferer = 'https://www.eporner.com/';
      final posterMatch = RegExp(r"EP\.video\.player\.poster\s*=\s*['\x22]([^'\x22]+)['\x22]").firstMatch(html);
      final ogImage = RegExp(
        r'<meta\s+property=["\x27]og:image["\x27]\s+content=["\x27]([^"\x27]+)["\x27]',
        caseSensitive: false,
      ).firstMatch(html);
      if (posterMatch != null && posterMatch.group(1) != null) {
        thumb = posterMatch.group(1)!.trim();
      } else if (ogImage != null && ogImage.group(1) != null) {
        thumb = ogImage.group(1)!.trim();
      }

      if (thumb != null && thumb.isNotEmpty) {
        thumb =
            '${AppConstants.cfWorkerProxyBase}${Uri.encodeComponent(thumb)}&referer=${Uri.encodeComponent(siteReferer)}';
      }

      // 4. Extract Hash & Vid for XHR
      final hashMatch = RegExp(r"EP\.video\.player\.hash\s*=\s*['\x22]([a-f0-9]{32})['\x22]").firstMatch(html);
      final vidHtmlMatch = RegExp(r"EP\.video\.player\.vid\s*=\s*['\x22]([a-zA-Z0-9]+)['\x22]").firstMatch(html);
      final effectiveVid = vidHtmlMatch?.group(1) ?? vid;
      final hash = hashMatch?.group(1);

      final Map<String, String> qualities = {};
      String? mainVideoUrl;

      if (effectiveVid != null && hash != null && hash.length == 32) {
        // Reverse-engineered Eporner hash packing algorithm: 4 hex 8-char blocks to radix 36
        final p1 = int.parse(hash.substring(0, 8), radix: 16).toRadixString(36);
        final p2 = int.parse(hash.substring(8, 16), radix: 16).toRadixString(36);
        final p3 = int.parse(hash.substring(16, 24), radix: 16).toRadixString(36);
        final p4 = int.parse(hash.substring(24, 32), radix: 16).toRadixString(36);
        final encodedHash = '$p1$p2$p3$p4';

        final xhrUri = Uri(
          scheme: 'https',
          host: workingIp,
          port: 443,
          path: '/xhr/video/$effectiveVid',
          queryParameters: {
            'hash': encodedHash,
            'domain': 'www.eporner.com',
            'fallback': 'false',
          },
        );

        try {
          final xhrReq = await client.getUrl(xhrUri).timeout(const Duration(seconds: 5));
          xhrReq.headers.set('Host', 'www.eporner.com');
          xhrReq.headers.set('User-Agent',
              'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36');
          xhrReq.headers.set('Accept', 'application/json, text/javascript, */*; q=0.01');
          xhrReq.headers.set('Referer', 'https://www.eporner.com/video-$effectiveVid/');
          xhrReq.headers.set('X-Requested-With', 'XMLHttpRequest');

          final xhrResp = await xhrReq.close().timeout(const Duration(seconds: 5));
          if (xhrResp.statusCode == 200) {
            final xhrBody = await xhrResp.transform(utf8.decoder).join();
            final Map<String, dynamic> xhrData = jsonDecode(xhrBody);
            final sources = xhrData['sources']?['mp4'] as Map<String, dynamic>?;
            if (sources != null) {
              for (final entry in sources.entries) {
                final qLabel = entry.key;
                final src = entry.value['src']?.toString();
                if (src != null && src.isNotEmpty) {
                  final proxied =
                      '${AppConstants.cfWorkerProxyBase}${Uri.encodeComponent(src)}&referer=${Uri.encodeComponent(siteReferer)}';
                  qualities[qLabel] = proxied;
                  if (entry.value['default'] == true || mainVideoUrl == null) {
                    mainVideoUrl = proxied;
                  }
                }
              }
            }
          }
        } catch (e) {
          debugPrint('Eporner XHR fetch error: $e');
        }
      }

      // Fallback: Check /dload/ redirect if XHR returned no sources
      if (mainVideoUrl == null && effectiveVid != null) {
        for (final q in ['720', '1080', '480', '360']) {
          try {
            final dloadUri = Uri(
              scheme: 'https',
              host: workingIp,
              port: 443,
              path: '/dload/$effectiveVid/$q/$effectiveVid.mp4',
            );
            final dloadReq = await client.getUrl(dloadUri).timeout(const Duration(seconds: 4));
            dloadReq.headers.set('Host', 'www.eporner.com');
            dloadReq.headers.set('User-Agent', 'Mozilla/5.0');
            dloadReq.followRedirects = false;
            final dloadResp = await dloadReq.close().timeout(const Duration(seconds: 4));
            final loc = dloadResp.headers.value('location');
            if (loc != null && loc.startsWith('http')) {
              final proxied =
                  '${AppConstants.cfWorkerProxyBase}${Uri.encodeComponent(loc)}&referer=${Uri.encodeComponent(siteReferer)}';
              qualities['${q}p'] = proxied;
              mainVideoUrl ??= proxied;
            }
          } catch (_) {}
        }
      }

      client.close();

      if (mainVideoUrl == null || mainVideoUrl.isEmpty) {
        return null;
      }

      // Prefer highest quality if available
      if (qualities.containsKey('1080p 60FPS HD')) {
        mainVideoUrl = qualities['1080p 60FPS HD'];
      } else if (qualities.containsKey('1080p HD')) {
        mainVideoUrl = qualities['1080p HD'];
      } else if (qualities.containsKey('720p 60FPS HD')) {
        mainVideoUrl = qualities['720p 60FPS HD'];
      } else if (qualities.containsKey('720p HD')) {
        mainVideoUrl = qualities['720p HD'];
      } else if (qualities.isNotEmpty) {
        mainVideoUrl = qualities.values.first;
      }

      return ExtractionResult(
        success: true,
        extractedMp4Url: mainVideoUrl,
        title: title,
        thumbnailUrl: thumb,
        category: '18+ / Adult',
        duration: duration,
        qualities: qualities.isNotEmpty ? qualities : null,
        headers: {
          'Referer': siteReferer,
          'Origin': 'https://www.eporner.com',
        },
        needsProxy: false,
        message: 'Eporner video stream extracted successfully 🚀',
      );
    } catch (e) {
      debugPrint('Client-side Eporner extraction error: $e');
      client?.close();
      return null;
    }
  }

  /// Checks if the URL belongs to HubDrive, HubCloud, GDFlix, Gamerxyt video distribution network
  static bool isHubDriveUrl(String url) {
    final lower = url.toLowerCase();
    return lower.contains('hubdrive') ||
        lower.contains('hubcloud') ||
        lower.contains('drivehub') ||
        lower.contains('gdflix') ||
        lower.contains('gamerxyt') ||
        lower.contains('cryptonewz.online') ||
        lower.contains('pixel.hubcloud') ||
        (lower.contains('googleusercontent.com') && lower.contains('video-downloads'));
  }

  /// Checks if URL is a PixelDrain link (landing page or direct file)
  static bool isPixeldrainUrl(String url) {
    final lower = url.toLowerCase();
    return lower.contains('pixeldrain.dev') || lower.contains('pixeldrain.com');
  }

  /// Resolves HubCloud 10Gbps redirect chain (pixel.hubcloud -> workers.dev -> cryptonewz -> Google CDN video link)
  static Future<String?> _resolve10GbpsRedirect(String initialUrl, {String? referer}) async {
    String curr = initialUrl;
    final client = http.Client();
    try {
      for (int i = 0; i < 6; i++) {
        final uri = Uri.parse(curr);
        if (uri.queryParameters.containsKey('link')) {
          final link = uri.queryParameters['link'];
          if (link != null && (link.contains('googleusercontent.com') || link.startsWith('http'))) {
            return link;
          }
        }

        final req = http.Request('GET', uri)
          ..followRedirects = false
          ..headers.addAll({
            'User-Agent':
                'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36',
          });
        if (referer != null) {
          req.headers['Referer'] = referer;
        }

        final streamed = await client.send(req).timeout(const Duration(seconds: 8));
        final location = streamed.headers['location'];
        if (location != null && location.isNotEmpty) {
          final nextUri = uri.resolve(location);
          if (nextUri.queryParameters.containsKey('link')) {
            final link = nextUri.queryParameters['link'];
            if (link != null && (link.contains('googleusercontent.com') || link.startsWith('http'))) {
              return link;
            }
          }
          curr = nextUri.toString();
          referer = uri.toString();
          continue;
        }

        if (streamed.statusCode == 200) {
          final body = await streamed.stream.bytesToString();
          final linkMatch = RegExp(r"""(?:link|href)\s*=\s*['"](https?://[^'"]*googleusercontent\.com/[^'"]+)['"]""").firstMatch(body);
          if (linkMatch != null && linkMatch.group(1) != null) {
            return linkMatch.group(1);
          }
        }
        break;
      }
    } catch (e) {
      debugPrint("Error resolving 10Gbps redirect: $e");
    } finally {
      client.close();
    }
    return null;
  }

  /// Direct high-speed extractor for PixelDrain links (pixeldrain.dev / pixeldrain.com)
  static Future<ExtractionResult?> _extractPixeldrainDirect(String rawUrl) async {
    try {
      final clean = cleanUrl(rawUrl);
      final idMatch = RegExp(r"""(?:/u/|/file/|/api/file/)([a-zA-Z0-9]+)""").firstMatch(clean);
      if (idMatch == null || idMatch.group(1) == null) return null;
      final fileId = idMatch.group(1)!;

      final infoUrl = 'https://pixeldrain.dev/api/file/$fileId/info';
      final resp = await http.get(Uri.parse(infoUrl), headers: {
        'User-Agent':
            'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36',
      }).timeout(const Duration(seconds: 8));

      String fileName = 'PixelDrain Video';
      if (resp.statusCode == 200 && resp.body.isNotEmpty) {
        final data = jsonDecode(resp.body);
        if (data is Map && data['name'] != null) {
          fileName = data['name'].toString();
        }
      }

      final directStreamUrl = 'https://pixeldrain.dev/api/file/$fileId';
      return ExtractionResult(
        success: true,
        extractedMp4Url: directStreamUrl,
        title: fileName,
        thumbnailUrl: 'https://pixeldrain.dev/api/file/$fileId/thumbnail',
        category: 'Movies',
        qualities: {
          'PixelDrain Direct': directStreamUrl,
        },
        headers: {
          'User-Agent':
              'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36',
          'Accept': 'video/x-matroska,video/webm,video/mp4,video/*;q=0.9,*/*;q=0.8',
        },
        message: 'PixelDrain video stream extracted successfully 🚀',
      );
    } catch (e) {
      debugPrint("PixelDrain direct extraction error: $e");
      return null;
    }
  }

  /// Client-side fast-path resolver for HubDrive / HubCloud / DriveHub / GDFlix / Gamerxyt video hosting networks
  static Future<ExtractionResult?> _extractHubDrive(String rawUrl) async {
    try {
      String currentUrl = cleanUrl(rawUrl);
      String extractedTitle = '';
      const defaultHeaders = {
        'User-Agent':
            'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36',
        'Accept': 'text/html,application/xhtml+xml,application/xml;q=0.9,image/avif,image/webp,*/*;q=0.8',
      };

      // Stage 0: Direct 10Gbps Google CDN link or HubCloud redirect
      if (currentUrl.contains('link=http')) {
        final uri = Uri.tryParse(currentUrl);
        final linkParam = uri?.queryParameters['link'];
        if (linkParam != null && linkParam.startsWith('http')) {
          return ExtractionResult(
            success: true,
            extractedMp4Url: linkParam,
            title: extractedTitle.isNotEmpty ? extractedTitle : "HubCloud 10Gbps Video",
            category: "Movies",
            qualities: {'10Gbps High-Speed (Google CDN)': linkParam},
            headers: {
              'User-Agent':
                  'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36',
            },
            message: "HubCloud 10Gbps stream extracted successfully!",
          );
        }
      }
      if (currentUrl.contains('pixel.hubcloud') || (currentUrl.contains('pixel.') && currentUrl.contains('/?id='))) {
        final gUrl = await _resolve10GbpsRedirect(currentUrl);
        if (gUrl != null && gUrl.isNotEmpty) {
          return ExtractionResult(
            success: true,
            extractedMp4Url: gUrl,
            title: extractedTitle.isNotEmpty ? extractedTitle : "HubCloud 10Gbps Video",
            category: "Movies",
            qualities: {'10Gbps High-Speed (Google CDN)': gUrl},
            headers: {
              'User-Agent':
                  'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36',
            },
            message: "HubCloud 10Gbps stream extracted successfully!",
          );
        }
      }
      // Stage 1: HubDrive File Page (e.g. hubdrive.pics/file/3104762054)
      if (currentUrl.contains('hubdrive') && currentUrl.contains('/file/')) {
        final resp = await http.get(Uri.parse(currentUrl), headers: defaultHeaders).timeout(const Duration(seconds: 15));
        if (resp.statusCode == 200 && resp.body.isNotEmpty) {
          final html = resp.body;
          // Extract Clean Title
          final titleMatch = RegExp(r'<title>(.*?)</title>', caseSensitive: false).firstMatch(html);
          if (titleMatch != null && titleMatch.group(1) != null) {
            extractedTitle = titleMatch.group(1)!.trim().replaceAll(RegExp(r'\s*-\s*HubDrive.*', caseSensitive: false), '');
          }

          // Search for HubCloud / Drive / Resolver Link
          final hubCloudMatch = RegExp(r'href=["\x27](https?://hubcloud\.[a-zA-Z0-9.-]+/drive/[a-zA-Z0-9_-]+)["\x27]', caseSensitive: false).firstMatch(html);
          if (hubCloudMatch != null && hubCloudMatch.group(1) != null) {
            currentUrl = hubCloudMatch.group(1)!;
          } else {
            final anyDriveMatch = RegExp(r'href=["\x27](https?://[^"\x27]*(?:hubcloud|drivehub|gdflix|gamerxyt)[^"\x27]*)["\x27]', caseSensitive: false).firstMatch(html);
            if (anyDriveMatch != null && anyDriveMatch.group(1) != null) {
              currentUrl = anyDriveMatch.group(1)!;
            }
          }
        }
      }

      // Stage 2: HubCloud Drive Page (e.g. hubcloud.ist/drive/e1pfp7lpfmo9ptn)
      if (currentUrl.contains('hubcloud') || currentUrl.contains('/drive/')) {
        final resp = await http.get(Uri.parse(currentUrl), headers: defaultHeaders).timeout(const Duration(seconds: 15));
        if (resp.statusCode == 200 && resp.body.isNotEmpty) {
          final html = resp.body.replaceAll('&amp;', '&');
          if (extractedTitle.isEmpty) {
            final h5Match = RegExp(r'<h5[^>]*>([^<]+)</h5>', caseSensitive: false).firstMatch(html);
            if (h5Match != null && h5Match.group(1) != null) {
              extractedTitle = h5Match.group(1)!.trim();
            } else {
              final titleMatch = RegExp(r'<title>(.*?)</title>', caseSensitive: false).firstMatch(html);
              if (titleMatch != null && titleMatch.group(1) != null) {
                extractedTitle = titleMatch.group(1)!.trim().replaceAll(RegExp(r'\s*-\s*HubCloud.*', caseSensitive: false), '');
              }
            }
          }

          // Extract Gamerxyt / Token Resolver link
          final resolverMatch = RegExp(r"""https?://gamerxyt\.com/hubcloud\.php\?[^\s"'<>]+""").firstMatch(html);
          if (resolverMatch != null) {
            currentUrl = resolverMatch.group(0)!;
          } else {
            final jsUrlMatch = RegExp(r'var\s+url\s*=\s*[\x27"](https?://[^\x27"]+)[\x27"]', caseSensitive: false).firstMatch(html);
            if (jsUrlMatch != null && jsUrlMatch.group(1) != null) {
              currentUrl = jsUrlMatch.group(1)!;
            }
          }
        }
      }

      // Stage 3: Gamerxyt / HubCloud Resolver Page
      if (currentUrl.contains('gamerxyt.com') || currentUrl.contains('hubcloud.php') || currentUrl.contains('token=')) {
        final resp = await http.get(Uri.parse(currentUrl), headers: {
          ...defaultHeaders,
          'Referer': 'https://hubcloud.ist/',
        }).timeout(const Duration(seconds: 15));
        if (resp.statusCode == 200 && resp.body.isNotEmpty) {
          final html = resp.body;
          final Map<String, String> qualities = {};
          String? directStreamUrl;

          // 1. Cloudflare R2 Direct Stream (Direct Presigned S3 Link - Best seek & speed)
          final r2Match = RegExp(r"""https?://[^\s"'<>]+\.r2\.cloudflarestorage\.com/[^\s"'<>]+""").firstMatch(html);
          if (r2Match != null) {
            final r2Url = r2Match.group(0)!.replaceAll('&amp;', '&');
            qualities['Cloudflare R2 (Direct)'] = r2Url;
            directStreamUrl = r2Url;
          }

          // 2. hbplay base64 decoded link / Bunker CDN
          final hbplayMatch = RegExp(r"""hbplay\.pages\.dev/\?u=([A-Za-z0-9+/=]+)""").firstMatch(html);
          if (hbplayMatch != null) {
            try {
              final decoded = utf8.decode(base64.decode(hbplayMatch.group(1)!));
              if (decoded.startsWith('http')) {
                qualities['High-Speed CDN Stream'] = decoded;
                directStreamUrl ??= decoded;
              }
            } catch (_) {}
          }

          // 3. Direct Bunker Monster CDN stream
          final bunkerMatch = RegExp(r"""https?://cdn\.bunker\.monster/[^\s"'<>]+""").firstMatch(html);
          if (bunkerMatch != null) {
            final bunkerUrl = bunkerMatch.group(0)!.replaceAll('&amp;', '&');
            qualities['Bunker CDN Fast'] = bunkerUrl;
            directStreamUrl ??= bunkerUrl;
          }

          // 4. 10Gbps High-Speed Stream (GPDL)
          final gpdlMatch = RegExp(r"""https?://gpdl\.[^\s"'<>]+""").firstMatch(html);
          if (gpdlMatch != null) {
            final gpdlUrl = gpdlMatch.group(0)!.replaceAll('&amp;', '&');
            qualities['10Gbps Fast Stream'] = gpdlUrl;
            directStreamUrl ??= gpdlUrl;
          }

          // 4b. HubCloud 10Gbps Server (Server : 10Gbps from pixel.hubcloud.* / workers.dev / cryptonewz)
          final hub10gbpsMatch = RegExp(r"""href=["'](https?://(?:pixel\.[^"'/]+|[^"'/]*workers\.dev|cryptonewz\.online)/[^"']+)["']""", caseSensitive: false).firstMatch(html) ??
              RegExp(r"""href=["'](https?://[^"']+)["'][^>]*>(?:(?!</a>)[\s\S])*?10Gbps""", caseSensitive: false).firstMatch(html);
          if (hub10gbpsMatch != null && hub10gbpsMatch.group(1) != null) {
            final tenGbpsRawUrl = hub10gbpsMatch.group(1)!.replaceAll('&amp;', '&');
            try {
              final directGoogleUrl = await _resolve10GbpsRedirect(tenGbpsRawUrl, referer: currentUrl);
              if (directGoogleUrl != null && directGoogleUrl.isNotEmpty) {
                qualities['10Gbps High-Speed (Google CDN)'] = directGoogleUrl;
                directStreamUrl = directGoogleUrl; // Primary: NO 6GB daily bandwidth limit!
              }
            } catch (e) {
              debugPrint("10Gbps redirect resolution note: $e");
            }
          }

          // 5. PixelDrain Stream (Anti-bot Honey-pot bypass: check JS 'var pxl = ...' first, then HTML)
          String? pixelId;
          String pixelDomain = 'pixeldrain.dev'; // Use .dev because .com is ISP-blocked in India
          final jsPxlMatch = RegExp(r"""var\s+pxl\s*=\s*['"]https?://pixeldrain\.([a-zA-Z0-9.-]+)/u/([a-zA-Z0-9]+)['"]""", caseSensitive: false).firstMatch(html);
          if (jsPxlMatch != null && jsPxlMatch.group(2) != null) {
            pixelDomain = jsPxlMatch.group(1) ?? 'pixeldrain.dev';
            pixelId = jsPxlMatch.group(2);
          } else {
            final pixelMatch = RegExp(r"""https?://pixeldrain\.([a-zA-Z0-9.-]+)/u/([a-zA-Z0-9]+)""").firstMatch(html);
            if (pixelMatch != null && pixelMatch.group(2) != null) {
              pixelDomain = pixelMatch.group(1) ?? 'pixeldrain.dev';
              pixelId = pixelMatch.group(2);
            }
          }
          if (pixelDomain.toLowerCase() == 'pixeldrain.com') {
            pixelDomain = 'pixeldrain.dev';
          }
          if (pixelId != null && pixelId.isNotEmpty) {
            final pdUrl = 'https://$pixelDomain/api/file/$pixelId';
            qualities['PixelDrain Direct'] = pdUrl;
            directStreamUrl ??= pdUrl;
          }

          // 6. Direct CDN stream fallback (e.g. .mkv / .mp4)
          final cdnMatch = RegExp(r"""https?://[^\s"'<>]+\.(?:mkv|mp4|webm)""").firstMatch(html);
          if (cdnMatch != null) {
            final cdnUrl = cdnMatch.group(0)!.replaceAll('&amp;', '&');
            qualities['Fast Stream (Original)'] = cdnUrl;
            directStreamUrl ??= cdnUrl;
          }

          if (directStreamUrl != null && directStreamUrl.isNotEmpty) {
            final isSignedStorage = directStreamUrl.contains('.r2.cloudflarestorage.com') ||
                directStreamUrl.contains('X-Amz-Signature');
            final Map<String, String> requestHeaders = {
              'User-Agent':
                  'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36',
              'Accept': 'video/x-matroska,video/webm,video/mp4,video/*;q=0.9,*/*;q=0.8',
            };
            if (!isSignedStorage) {
              requestHeaders['Referer'] = currentUrl;
            }

            return ExtractionResult(
              success: true,
              extractedMp4Url: directStreamUrl,
              title: extractedTitle.isNotEmpty ? extractedTitle : "HubDrive Video",
              category: "Movies",
              qualities: qualities.isNotEmpty ? qualities : null,
              headers: requestHeaders,
              message: "HubDrive fast stream extracted successfully!",
            );
          }
        }
      }
    } catch (e) {
      debugPrint("Client-side HubDrive extraction error: $e");
    }
    return null;
  }

  /// Checks if URL is a Telegram message/media link
  static bool isTelegramUrl(String url) {
    if (url.isEmpty) return false;
    final lower = url.toLowerCase();
    return lower.contains('t.me/') ||
        lower.contains('telegram.me/') ||
        lower.contains('telegram.dog/') ||
        lower.contains('web.telegram.org/') ||
        lower.startsWith('tg://');
  }

  /// Parses various Telegram URL formats and returns chat target and message id
  static ({String chatTarget, int messageId})? parseTelegramUrl(String rawUrl) {
    final clean = rawUrl.trim().replaceAll(RegExp(r'[\x27\x22]'), '').split('?').first.split('#').first;

    // 1. Web Telegram URLs: web.telegram.org/[ak]/#-1001234567890_1738
    final webMatch = RegExp(r'web\.telegram\.org/[ak]/#(-?\d+)_(\d+)', caseSensitive: false).firstMatch(rawUrl);
    if (webMatch != null && webMatch.group(1) != null && webMatch.group(2) != null) {
      final msgId = int.tryParse(webMatch.group(2)!);
      if (msgId != null) {
        return (chatTarget: webMatch.group(1)!, messageId: msgId);
      }
    }

    // 2. Web Telegram @channel: web.telegram.org/[ak]/#@channel_1738
    final webUserMatch = RegExp(r'web\.telegram\.org/[ak]/#@([a-zA-Z0-9_]+)_(\d+)', caseSensitive: false).firstMatch(rawUrl);
    if (webUserMatch != null && webUserMatch.group(1) != null && webUserMatch.group(2) != null) {
      final msgId = int.tryParse(webUserMatch.group(2)!);
      if (msgId != null) {
        return (chatTarget: webUserMatch.group(1)!, messageId: msgId);
      }
    }

    // 3. Deep links: tg://resolve?domain=channel&post=1738
    final tgMatch = RegExp(r'tg://resolve\?domain=([a-zA-Z0-9_]+)&post=(\d+)', caseSensitive: false).firstMatch(rawUrl);
    if (tgMatch != null && tgMatch.group(1) != null && tgMatch.group(2) != null) {
      final msgId = int.tryParse(tgMatch.group(2)!);
      if (msgId != null) {
        return (chatTarget: tgMatch.group(1)!, messageId: msgId);
      }
    }

    // 4. Private channel link: t.me/c/<channel_id>/[topic_id/]<msg_id>
    final cMatch = RegExp(r'(?:t(?:elegram)?\.me|telegram\.dog)/c/(\d+)(?:/\d+)?/(\d+)', caseSensitive: false).firstMatch(clean);
    if (cMatch != null && cMatch.group(1) != null && cMatch.group(2) != null) {
      final rawId = cMatch.group(1)!;
      final chatId = "-100$rawId";
      final msgId = int.tryParse(cMatch.group(2)!);
      if (msgId != null) {
        return (chatTarget: chatId, messageId: msgId);
      }
    }

    // 5. Public channel link: t.me/[s/]<channel_slug>/[topic_id/]<msg_id>
    final pubMatch = RegExp(r'(?:t(?:elegram)?\.me|telegram\.dog)/(?:s/)?([a-zA-Z0-9_]+)(?:/\d+)?/(\d+)', caseSensitive: false).firstMatch(clean);
    if (pubMatch != null && pubMatch.group(1) != null && pubMatch.group(2) != null) {
      final slug = pubMatch.group(1)!;
      final msgId = int.tryParse(pubMatch.group(2)!);
      if (msgId != null) {
        return (chatTarget: slug, messageId: msgId);
      }
    }

    return null;
  }

  /// High-speed client-side Telegram extractor:
  /// 1. Instantly builds direct stream URL & server thumbnail URL
  /// 2. For public channels, scrapes Telegram's official high-speed CDN preview for 0ms video poster & title
  static Future<ExtractionResult?> _extractTelegram(String cleanUrl, {bool forceRefresh = false}) async {
    final parsed = parseTelegramUrl(cleanUrl);
    if (parsed == null) return null;

    final chatTarget = parsed.chatTarget;
    final messageId = parsed.messageId;

    final backendBase = AppConstants.telegramStreamerUrl.replaceAll(RegExp(r'/+$'), '');
    final streamUrl = "$backendBase/stream/$chatTarget/$messageId";
    String thumbUrl = "$backendBase/thumb/$chatTarget/$messageId";
    String title = "Telegram Video $messageId";

    // For public channels (not starting with -100), fetch Telegram's official high-speed preview CDN
    if (!chatTarget.startsWith('-100')) {
      try {
        final previewUri = Uri.parse("https://t.me/s/$chatTarget/$messageId");
        final res = await http.get(
          previewUri,
          headers: {
            'User-Agent':
                'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36',
          },
        ).timeout(const Duration(milliseconds: 1800));

        if (res.statusCode == 200) {
          final body = res.body;

          // 1. Extract og:image / Telegram CDN thumbnail
          final ogImageMatch = RegExp(
            r'<meta\s+property=["\x27]og:image["\x27]\s+content=["\x27](https://[^"\x27]+)["\x27]',
            caseSensitive: false,
          ).firstMatch(body);

          final bgThumbMatch = RegExp(
            r'background-image:url\(["\x27]?(https://[^"\x27\)]+)["\x27]?\)',
            caseSensitive: false,
          ).firstMatch(body);

          if (ogImageMatch != null &&
              ogImageMatch.group(1) != null &&
              !ogImageMatch.group(1)!.contains('telegram-logo')) {
            thumbUrl = ogImageMatch.group(1)!;
          } else if (bgThumbMatch != null && bgThumbMatch.group(1) != null) {
            thumbUrl = bgThumbMatch.group(1)!;
          }

          // 2. Extract og:title or text
          final ogTitleMatch = RegExp(
            r'<meta\s+property=["\x27]og:title["\x27]\s+content=["\x27]([^"\x27]+)["\x27]',
            caseSensitive: false,
          ).firstMatch(body);

          if (ogTitleMatch != null &&
              ogTitleMatch.group(1) != null &&
              ogTitleMatch.group(1)!.trim().isNotEmpty) {
            final t = ogTitleMatch.group(1)!.trim();
            if (t != "Telegram: Contact" && !t.startsWith("Telegram:")) {
              title = t;
            }
          }
        }
      } catch (e) {
        debugPrint("Telegram preview metadata scraping note: $e");
      }
    }

    return ExtractionResult(
      success: true,
      extractedMp4Url: streamUrl,
      thumbnailUrl: thumbUrl,
      title: title,
      category: "Telegram",
      message: "Extracted via Telegram High-Speed Engine 🚀",
    );
  }

  /// High-speed client-side Instagram extractor:
  /// 1. Extracts shortcode and determines if it's a Reel, Post, or TV video.
  /// 2. Bypasses Render 429 block by querying Cloudflare Worker proxy and direct embed.
  /// 3. Extracts clean video stream or canonical embed stream with thumbnail and title.
  static Future<ExtractionResult?> _extractInstagram(String cleanUrl, {bool forceRefresh = false}) async {
    final clean = cleanUrl.trim();
    final lower = clean.toLowerCase();
    if (!lower.contains('instagram.com') && !lower.contains('instagr.am')) return null;

    final regExp = RegExp(
      r'instagram\.com/(?:[^/]+/)?(?:p|reels?|tv|share/(?:reel|p))/([a-zA-Z0-9_-]+)',
      caseSensitive: false,
    );
    final match = regExp.firstMatch(clean);
    final shortcode = match?.group(1);
    if (shortcode == null || shortcode.isEmpty) return null;

    final isReel = lower.contains('reel');
    final embedUrl = isReel
        ? "https://www.instagram.com/reel/$shortcode/embed/"
        : "https://www.instagram.com/p/$shortcode/embed/";

    String title = isReel ? "Instagram Reel" : "Instagram Video";
    String thumbnailUrl = "";
    String? directMp4Url;

    // Try fetching embed page via Cloudflare Worker proxy (bypasses ISP/Render 429 rate limit)
    try {
      final proxyTarget = "${AppConstants.cfWorkerProxyBase}${Uri.encodeComponent(embedUrl)}";
      final res = await http.get(
        Uri.parse(proxyTarget),
        headers: {
          'User-Agent':
              'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36',
          'Referer': 'https://www.instagram.com/',
        },
      ).timeout(const Duration(milliseconds: 3500));

      if (res.statusCode == 200 && res.body.isNotEmpty) {
        final body = res.body;

        // 1. Direct .mp4 video stream in embed payload (e.g. video_url or escaped URL)
        final videoUrlMatch = RegExp(
          r'video_url["\x27]?\s*:\s*["\x27](https?:\\?\\?\/\\?\\?\/[^"\x27]+\.mp4[^"\x27]*)["\x27]',
          caseSensitive: false,
        ).firstMatch(body);

        final srcVideoMatch = RegExp(
          r'<video[^>]+src=["\x27](https?:\\?\\?\/\\?\\?\/[^"\x27]+\.mp4[^"\x27]*)["\x27]',
          caseSensitive: false,
        ).firstMatch(body);

        final rawVid = videoUrlMatch?.group(1) ?? srcVideoMatch?.group(1);
        if (rawVid != null && rawVid.isNotEmpty) {
          directMp4Url = rawVid
              .replaceAll(r'\/', '/')
              .replaceAll(r'\u0026', '&')
              .replaceAll(r'\u0025', '%')
              .trim();
        }

        // 2. Poster thumbnail
        final ogImgMatch = RegExp(
          r'<meta\s+property=["\x27]og:image["\x27]\s+content=["\x27](https://[^"\x27]+)["\x27]',
          caseSensitive: false,
        ).firstMatch(body);

        final displayUrlMatch = RegExp(
          r'display_url["\x27]?\s*:\s*["\x27](https?:\\?\\?\/\\?\\?\/[^"\x27]+)["\x27]',
          caseSensitive: false,
        ).firstMatch(body);

        final rawThumb = ogImgMatch?.group(1) ?? displayUrlMatch?.group(1);
        if (rawThumb != null && rawThumb.isNotEmpty) {
          thumbnailUrl = rawThumb
              .replaceAll(r'\/', '/')
              .replaceAll(r'\u0026', '&')
              .trim();
        }

        // 3. Title / Caption
        final ogTitleMatch = RegExp(
          r'<meta\s+property=["\x27]og:title["\x27]\s+content=["\x27]([^"\x27]+)["\x27]',
          caseSensitive: false,
        ).firstMatch(body);
        if (ogTitleMatch != null && ogTitleMatch.group(1) != null) {
          final t = ogTitleMatch.group(1)!.trim();
          if (t.isNotEmpty && !t.toLowerCase().contains("login")) {
            title = t;
          }
        }
      }
    } catch (e) {
      debugPrint("Instagram embed metadata scraping note: $e");
    }

    final effectivePlayUrl = (directMp4Url != null && directMp4Url.isNotEmpty)
        ? directMp4Url
        : embedUrl;

    return ExtractionResult(
      success: true,
      extractedMp4Url: effectivePlayUrl,
      title: title,
      thumbnailUrl: thumbnailUrl,
      category: isReel ? "Shorts" : "Instagram",
      headers: const {
        'Referer': 'https://www.instagram.com/',
        'Origin': 'https://www.instagram.com',
        'User-Agent':
            'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36',
      },
      message: directMp4Url != null
          ? "Instagram HD video stream ready ⚡"
          : "Instagram reel ready to play ⚡",
    );
  }
}
