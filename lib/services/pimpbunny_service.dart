import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:html/parser.dart' as html_parser;
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../models/pimpbunny_model.dart';
import '../models/link_model.dart';
import '../providers/auth_provider.dart';
import '../providers/link_provider.dart';
import '../utils/constants.dart';
import '../views/player/video_player_screen.dart';
import 'backend_extractor_service.dart';
import 'extractors/models/extraction_result.dart';
import 'plugin_service.dart';
import 'watch_history_service.dart';

/// Cache Entry for PimpBunny Requests
class _PimpbunnyCacheEntry<T> {
  final T data;
  final DateTime expiresAt;
  _PimpbunnyCacheEntry(this.data, {Duration ttl = const Duration(minutes: 6)})
      : expiresAt = DateTime.now().add(ttl);
  bool get isExpired => DateTime.now().isAfter(expiresAt);
}

/// Central Core Service for PimpBunny Video Scraping, Stream Resolution & In-App Playback
class PimpbunnyService {
  static final PimpbunnyService instance = PimpbunnyService._internal();
  PimpbunnyService._internal();

  static final http.Client _client = http.Client();
  static final Map<String, _PimpbunnyCacheEntry<List<PimpbunnyVideoItem>>> _catalogCache = {};
  static final Map<String, _PimpbunnyCacheEntry<PimpbunnyVideoDetail>> _detailCache = {};

  static const String pluginId = 'com.community.pimpbunny';
  static const String defaultBaseUrl = 'https://pimpbunny.com';

  static const Map<String, String> requestHeaders = {
    'User-Agent':
        'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36',
    'Accept':
        'text/html,application/xhtml+xml,application/xml;q=0.9,image/avif,image/webp,*/*;q=0.8',
    'Accept-Language': 'en-US,en;q=0.9',
    'Referer': 'https://pimpbunny.com/',
  };

  /// Cleans and sanitizes PimpBunny image URLs:
  /// - Strips base64/data:image dummy placeholders.
  /// - Replaces unencoded spaces with %20.
  /// - Converts AVIF to WebP format for fast hardware-accelerated decoding.
  /// - Ensures valid https scheme.
  static String sanitizePimpbunnyImageUrl(String rawUrl) {
    if (rawUrl.isEmpty || rawUrl.startsWith('data:image')) return '';
    var url = rawUrl.trim();
    if (url.startsWith('//')) {
      url = 'https:$url';
    } else if (url.startsWith('/')) {
      url = '$defaultBaseUrl$url';
    }
    // Encode spaces
    if (url.contains(' ')) {
      url = url.replaceAll(' ', '%20');
    }
    // Convert format=avif to format=webp for fast decoding
    if (url.contains('format=avif')) {
      url = url.replaceAll('format=avif', 'format=webp');
    }
    return url;
  }

  /// Check whether PimpBunny plugin is installed in PluginService
  bool isInstalled() {
    return PluginService.instance.installedPlugins
        .any((p) => (p.id == pluginId || p.id.contains('pimpbunny')) && p.isInstalled);
  }

  // â”€â”€ 0. HTTP FETCHING ENGINE (DIRECT FIRST + EDGE PROXY FALLBACK) â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€

  Future<String> _fetchHtml(String targetUrl, {bool allowProxyFallback = true}) async {
    var clean = targetUrl.trim();
    if (!clean.startsWith('http')) {
      if (!clean.startsWith('/')) clean = '/$clean';
      clean = '$defaultBaseUrl$clean';
    }

    // 1. Direct fetch (PimpBunny works directly without blocking).
    //    The watch page is intermittently slow (10-40s), so a single failed
    //    attempt is retried before giving up.
    for (var attempt = 0; attempt < 2; attempt++) {
      try {
        final res = await _client
            .get(Uri.parse(clean), headers: requestHeaders)
            .timeout(const Duration(seconds: 30));
        if (res.statusCode >= 200 &&
            res.statusCode < 300 &&
            res.body.isNotEmpty) {
          return res.body;
        }
      } catch (e) {
        debugPrint("PimpBunny direct fetch attempt ${attempt + 1} failed: $e");
      }
    }

    // 2. Fallback: Edge Worker Proxy (bypasses local ISP blocks if any).
    //    NEVER used for watch pages: a token minted by the Cloudflare edge is
    //    rejected by the PimpBunny CDN (HTTP 403) and produces a dead stream
    //    URL, so the Go extraction endpoint / same-host relay must be used
    //    instead for those.
    if (allowProxyFallback) {
      try {
        final proxyUrl =
            '${AppConstants.cfWorkerProxyBase}${Uri.encodeComponent(clean)}&referer=${Uri.encodeComponent('https://pimpbunny.com/')}';
        final res = await _client
            .get(Uri.parse(proxyUrl), headers: requestHeaders)
            .timeout(const Duration(seconds: 20));
        if (res.statusCode >= 200 &&
            res.statusCode < 300 &&
            res.body.isNotEmpty) {
          return res.body;
        }
      } catch (_) {}
    }

    return '';
  }

  // â”€â”€ 1. VIDEO CATALOG & FILTERED LISTING â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€

  /// Fetches videos list with pagination, category slug, sort, or custom URL
  Future<List<PimpbunnyVideoItem>> fetchVideos({
    int page = 1,
    String? categorySlug,
    String? sort,
    String? customUrl,
  }) async {
    final cacheKey = '$page|${categorySlug ?? ""}|${sort ?? ""}|${customUrl ?? ""}';
    final cached = _catalogCache[cacheKey];
    if (cached != null && !cached.isExpired && cached.data.isNotEmpty) {
      return cached.data;
    }

    String url;
    if (customUrl != null && customUrl.isNotEmpty) {
      url = customUrl;
    } else if (categorySlug != null && categorySlug.isNotEmpty) {
      final slug = categorySlug.toLowerCase().trim();
      if (slug == 'all' || slug.isEmpty) {
        url = page == 1 ? '$defaultBaseUrl/videos/' : '$defaultBaseUrl/videos/$page/';
      } else if (slug == 'trending') {
        url = page == 1 ? '$defaultBaseUrl/trending/' : '$defaultBaseUrl/trending/$page/';
      } else if (slug == 'most-viewed') {
        url = page == 1
            ? '$defaultBaseUrl/videos/?sort_by=video_viewed'
            : '$defaultBaseUrl/videos/$page/?sort_by=video_viewed';
      } else if (slug == 'top-rated') {
        url = page == 1
            ? '$defaultBaseUrl/videos/?sort_by=rating'
            : '$defaultBaseUrl/videos/$page/?sort_by=rating';
      } else {
        url = page == 1
            ? '$defaultBaseUrl/categories/${Uri.encodeComponent(slug)}/'
            : '$defaultBaseUrl/categories/${Uri.encodeComponent(slug)}/$page/';
      }
    } else if (sort != null && sort.isNotEmpty) {
      url = page == 1
          ? '$defaultBaseUrl/videos/?sort_by=$sort'
          : '$defaultBaseUrl/videos/$page/?sort_by=$sort';
    } else {
      url = page == 1 ? '$defaultBaseUrl/videos/' : '$defaultBaseUrl/videos/$page/';
    }

    try {
      final html = await _fetchHtml(url);
      if (html.isNotEmpty) {
        final items = _parseVideoCards(html);
        if (items.isNotEmpty) {
          _catalogCache[cacheKey] = _PimpbunnyCacheEntry(items);
          return items;
        }
      }
    } catch (e) {
      debugPrint("Error fetching PimpBunny videos: $e");
    }
    return [];
  }

  // â”€â”€ 2. SEARCH ENGINE â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€

  /// Search videos by keyword query
  Future<List<PimpbunnyVideoItem>> searchVideos(String query, {int page = 1}) async {
    final cleanQ = query.trim().replaceAll(RegExp(r'\s+'), '-');
    if (cleanQ.isEmpty) return [];

    final cacheKey = 'search|$cleanQ|$page';
    final cached = _catalogCache[cacheKey];
    if (cached != null && !cached.isExpired && cached.data.isNotEmpty) {
      return cached.data;
    }

    final url = page == 1
        ? '$defaultBaseUrl/search/${Uri.encodeComponent(cleanQ)}/'
        : '$defaultBaseUrl/search/${Uri.encodeComponent(cleanQ)}/$page/';

    try {
      final html = await _fetchHtml(url);
      if (html.isNotEmpty) {
        final items = _parseVideoCards(html);
        if (items.isNotEmpty) {
          _catalogCache[cacheKey] = _PimpbunnyCacheEntry(items);
          return items;
        }
      }
    } catch (e) {
      debugPrint("Error searching PimpBunny videos: $e");
    }
    return [];
  }

  // â”€â”€ 3. CARD PARSER â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€

  /// Parse video cards from HTML (KVS ui-card-video structure)
  List<PimpbunnyVideoItem> _parseVideoCards(String html) {
    final List<PimpbunnyVideoItem> list = [];
    final seenIds = <String>{};

    // Approach 1: Regex extraction for speed & resilience
    final cardMatches = RegExp(
      r'<div[^>]*class="[^"]*ui-card-video[^"]*"[^>]*>(.*?)(?=<div[^>]*class="[^"]*ui-card-video[^"]*"|$)',
      dotAll: true,
    ).allMatches(html);

    for (final cm in cardMatches) {
      final chunk = cm.group(1) ?? '';
      final item = _parseSingleCard(chunk);
      if (item != null && item.url.isNotEmpty && !seenIds.contains(item.id)) {
        seenIds.add(item.id);
        list.add(item);
      }
    }

    // Approach 2: If regex yielded few results, fallback to HTML DOM Parser
    if (list.length < 5) {
      try {
        final doc = html_parser.parse(html);
        final cardElements = doc.querySelectorAll('div.ui-card-video, div.b6m-video');
        for (final el in cardElements) {
          final linkEl = el.querySelector('a.ui-card-link__KxRw6l, a[href*="/videos/"]');
          if (linkEl == null) continue;
          final href = linkEl.attributes['href'] ?? '';
          if (href == '#' || !href.contains('/videos/')) continue;

          // Skip sponsored ad elements / iframes without real content
          final inner = el.innerHtml;
          if (inner.contains('sponsored') ||
              inner.contains('dreamserve') ||
              inner.contains('<iframe') ||
              inner.contains('>AD<')) {
            continue;
          }

          final fullUrl = href.startsWith('http') ? href : '$defaultBaseUrl$href';
          final slugMatch = RegExp(r'/videos/([^/]+)').firstMatch(fullUrl);
          final id = slugMatch?.group(1) ?? '';
          if (id.isEmpty || seenIds.contains(id)) continue;

          final imgEl = el.querySelector('img');
          var poster = imgEl?.attributes['data-original'] ??
              imgEl?.attributes['data-webp'] ??
              imgEl?.attributes['src'] ??
              '';
          poster = sanitizePimpbunnyImageUrl(poster);
          if (poster.isEmpty) continue;

          final previewMp4 = imgEl?.attributes['data-preview'] ?? '';
          final title = imgEl?.attributes['alt'] ??
              linkEl.attributes['title'] ??
              id.replaceAll('-', ' ');

          // Duration
          String duration = '';
          for (final node in el.querySelectorAll('div, span')) {
            final text = node.text.trim();
            if (RegExp(r'^\d{1,2}:\d{2}(?::\d{2})?$').hasMatch(text)) {
              duration = text;
              break;
            }
          }

          // Views & Uploader
          String views = '';
          String uploader = '';
          final spans = el.querySelectorAll('span');
          for (final sp in spans) {
            final t = sp.text.trim();
            if (t.contains('K') || t.contains('M') || RegExp(r'^\d+$').hasMatch(t)) {
              views = t;
            } else if (t.isNotEmpty && uploader.isEmpty && !t.contains(':')) {
              uploader = t;
            }
          }

          seenIds.add(id);
          list.add(PimpbunnyVideoItem(
            id: id,
            title: title,
            url: fullUrl,
            posterUrl: poster,
            previewVideoUrl: previewMp4,
            duration: duration,
            views: views,
            uploader: uploader,
          ));
        }
      } catch (e) {
        debugPrint("Error in DOM parser fallback for PimpBunny: $e");
      }
    }

    return list;
  }

  PimpbunnyVideoItem? _parseSingleCard(String chunk) {
    // 0. Filter out sponsored ad blocks / iframes with no video
    if (chunk.contains('sponsored') ||
        chunk.contains('dreamserve') ||
        chunk.contains('<iframe') ||
        chunk.contains('>AD<')) {
      return null;
    }

    // 1. Link & ID
    final hrefMatch = RegExp(r'href="(https://pimpbunny\.com/videos/[^"/]+/?|/videos/[^"/]+/?)"').firstMatch(chunk);
    if (hrefMatch == null) return null;
    var rawHref = hrefMatch.group(1)!;
    if (rawHref == '#' || rawHref.isEmpty) return null;
    final fullUrl = rawHref.startsWith('http') ? rawHref : '$defaultBaseUrl$rawHref';

    final idMatch = RegExp(r'/videos/([^/]+)').firstMatch(fullUrl);
    final id = idMatch?.group(1) ?? '';
    if (id.isEmpty) return null;

    // 2. Poster & Preview
    final posterMatch = RegExp(r'data-original="([^"]+)"').firstMatch(chunk) ??
        RegExp(r'data-webp="([^"]+)"').firstMatch(chunk) ??
        RegExp(r'<img[^>]+src="(https://[^"]+)"').firstMatch(chunk);
    var posterUrl = posterMatch?.group(1) ?? '';
    posterUrl = sanitizePimpbunnyImageUrl(posterUrl);
    if (posterUrl.isEmpty) {
      // Must have valid poster URL to avoid blank/broken cards
      return null;
    }

    final previewMatch = RegExp(r'data-preview="([^"]+)"').firstMatch(chunk);
    final previewMp4 = previewMatch?.group(1) ?? '';

    // 3. Title
    final titleMatch = RegExp(r'alt="([^"]+)"').firstMatch(chunk) ??
        RegExp(r'title="([^"]+)"').firstMatch(chunk);
    var title = titleMatch?.group(1)?.trim() ?? id.replaceAll('-', ' ');
    title = title.replaceAll(RegExp(r'\|.*$'), '').replaceAll(RegExp(r'\-.*PimpBunny.*$', caseSensitive: false), '').trim();

    // 4. Duration
    final durMatch = RegExp(r'>(\d{1,2}:\d{2}(?::\d{2})?)<').firstMatch(chunk);
    final duration = durMatch?.group(1) ?? '';

    // 5. Views & Uploader
    final spanMatches = RegExp(r'<span[^>]*>([^<]+)</span>').allMatches(chunk).map((m) => m.group(1)!.trim()).toList();
    String views = '';
    String uploader = '';
    for (final s in spanMatches) {
      if (RegExp(r'^\d+(\.\d+)?[KM]?$', caseSensitive: false).hasMatch(s)) {
        views = s;
      } else if (uploader.isEmpty && s.length > 2 && !s.contains(':')) {
        uploader = s;
      }
    }

    // Determine quality badge
    String quality = 'HD';
    if (chunk.contains('4K') || chunk.contains('2160p')) {
      quality = '4K';
    } else if (chunk.contains('1080p') || chunk.contains('FHD')) {
      quality = '1080p';
    }

    return PimpbunnyVideoItem(
      id: id,
      title: title.isNotEmpty ? title : 'PimpBunny Video',
      url: fullUrl,
      posterUrl: posterUrl,
      previewVideoUrl: previewMp4,
      duration: duration,
      quality: quality,
      views: views,
      uploader: uploader,
    );
  }

  // ── 3.5. ONLYFANS CREATORS & MODELS ────────────────────────────────────────

  /// Fetches OnlyFans creators / models list with filters and sorting
  Future<List<PimpbunnyCreatorItem>> fetchCreators({
    String filter = 'all', // 'all', 'verified', 'collab', 'male'
    String sort = '',      // 'video_viewed_count', 'added_date', 'title'
    int page = 1,
  }) async {
    String url;
    if (filter == 'verified') {
      url = page > 1
          ? '$defaultBaseUrl/models/$page/'
          : '$defaultBaseUrl/models/';
    } else if (filter == 'collab') {
      url = page > 1
          ? '$defaultBaseUrl/models/$page/?model_type=collab'
          : '$defaultBaseUrl/models/?model_type=collab';
    } else if (filter == 'male') {
      url = page > 1
          ? '$defaultBaseUrl/male-models/$page/'
          : '$defaultBaseUrl/male-models/';
    } else {
      url = page > 1
          ? '$defaultBaseUrl/onlyfans-creators/$page/'
          : '$defaultBaseUrl/onlyfans-creators/';
      if (sort.isNotEmpty) {
        url += '?sort_by=$sort';
      }
    }

    try {
      final html = await _fetchHtml(url);
      final items = _parseCreatorsFromHtml(html, defaultFilter: filter);
      if (items.isNotEmpty) return items;
    } catch (e) {
      debugPrint("Error fetching PimpBunny creators: $e");
    }

    if (page == 1 && (filter == 'all' || filter == 'verified')) {
      return PimpbunnyCreatorItem.defaultTopCreators;
    }
    return [];
  }

  List<PimpbunnyCreatorItem> _parseCreatorsFromHtml(
    String html, {
    String defaultFilter = 'all',
  }) {
    final list = <PimpbunnyCreatorItem>[];
    final chunks = html.split(RegExp(r'<div class="[^"]*ui-card-model'));

    for (int i = 1; i < chunks.length; i++) {
      final item = _parseSingleCreatorCard(chunks[i], defaultFilter: defaultFilter);
      if (item != null) {
        list.add(item);
      }
    }

    return list;
  }

  PimpbunnyCreatorItem? _parseSingleCreatorCard(
    String chunk, {
    String defaultFilter = 'all',
  }) {
    // 1. Link & ID
    final hrefMatch = RegExp(r'href="([^"]+)"').firstMatch(chunk);
    final href = hrefMatch?.group(1) ?? '';
    final fullUrl = href.startsWith('http') ? href : '$defaultBaseUrl$href';

    final id = href.replaceAll(RegExp(r'.*/(?:onlyfans-creators|models|male-models)/([^/]+)/?'), r'$1');

    // 2. Avatar / Thumbnail
    final imgMatch = RegExp(r'data-original="([^"]+)"').firstMatch(chunk) ??
        RegExp(r'data-webp="([^"]+)"').firstMatch(chunk) ??
        RegExp(r'src="([^"]+)"').firstMatch(chunk);
    var avatarUrl = imgMatch?.group(1) ?? '';
    avatarUrl = sanitizePimpbunnyImageUrl(avatarUrl);

    // 3. Rank
    final rankMatch = RegExp(r'<span>(#\d+)</span>').firstMatch(chunk);
    final rank = rankMatch?.group(1) ?? '';

    // 4. Name
    final titleMatch = RegExp(r'<div class="text-truncate">([^<]+)</div>').firstMatch(chunk) ??
        RegExp(r'alt="([^"]+)"').firstMatch(chunk);
    final name = titleMatch?.group(1)?.trim() ?? id.replaceAll('-', ' ');
    if (name.isEmpty) return null;

    // 5. Videos Count & Views Count
    final videosMatch = RegExp(r'<div>(\d+\s*videos?)</div>', caseSensitive: false).firstMatch(chunk);
    final videosCount = videosMatch?.group(1)?.trim() ?? '';

    final viewsMatch = RegExp(r'<span>([0-9.]+[KM]?)</span>').firstMatch(chunk);
    final viewsCount = viewsMatch?.group(1)?.trim() ?? '';

    final isVerified = chunk.contains('Verified') || defaultFilter == 'verified' || fullUrl.contains('/models/');

    return PimpbunnyCreatorItem(
      id: id.isNotEmpty ? id : name.toLowerCase().replaceAll(' ', '-'),
      name: name,
      rank: rank,
      avatarUrl: avatarUrl,
      videosCount: videosCount,
      viewsCount: viewsCount,
      pageUrl: fullUrl,
      isVerified: isVerified,
      category: defaultFilter,
    );
  }

  // ── 4. VIDEO DETAIL & DIRECT STREAM EXTRACTION ──────────────────────────────

  /// Fetches video details, multi-resolution direct MP4 streams, and related clips
  Future<PimpbunnyVideoDetail?> fetchVideoDetail(PimpbunnyVideoItem video) {
    final cached = _detailCache[video.url];
    if (cached != null && !cached.isExpired) {
      return Future.value(cached.data);
    }

    // De-duplicate concurrent requests: the detail screen, the player fast-path
    // and the Go relay resolver can all ask for the same page at once, and the
    // watch page is slow enough that duplicate fetches are very visible.
    final existing = _detailInflight[video.url];
    if (existing != null) return existing;

    final future = _fetchVideoDetailUncached(video);
    _detailInflight[video.url] = future;
    future.whenComplete(() => _detailInflight.remove(video.url));
    return future;
  }

  static final Map<String, Future<PimpbunnyVideoDetail?>> _detailInflight = {};

  /// Relay URL resolved by the Go engine, keyed by watch page URL. The player
  /// reads this so its retry can switch to the relay without another round trip.
  final Map<String, String> _relayUrls = {};

  String? cachedRelayUrl(String pageUrl) => _relayUrls[pageUrl];

  Future<PimpbunnyVideoDetail?> _fetchVideoDetailUncached(PimpbunnyVideoItem video) async {
    try {
      final html = await _fetchHtml(video.url, allowProxyFallback: false);
      if (html.isEmpty) {
        return await _buildDetailFromServer(video);
      }

      final qualities = <String, String>{};
      String title = video.title;
      String description = '';
      String duration = video.duration;
      String uploader = video.uploader;
      String views = video.views;
      String rating = video.rating;
      final tags = <String>[];
      final categories = <String>[];
      String posterUrl = video.posterUrl;
      final ogImg = RegExp(r'<meta\s+property=["\x27]og:image["\x27]\s+content=["\x27]([^"\x27]+)["\x27]', caseSensitive: false).firstMatch(html);
      final prevMatch = RegExp(r"preview_url\s*:\s*['\x22]([^'\x22]+)['\x22]").firstMatch(html);
      if (ogImg != null && ogImg.group(1) != null) {
        posterUrl = ogImg.group(1)!.trim();
      } else if (prevMatch != null && prevMatch.group(1) != null) {
        posterUrl = prevMatch.group(1)!.trim();
      }

      final durMeta = RegExp(r'<meta\s+property=["\x27]video:duration["\x27]\s+content=["\x27](\d+)["\x27]', caseSensitive: false).firstMatch(html);
      if (durMeta != null && durMeta.group(1) != null) {
        final totalSecs = int.tryParse(durMeta.group(1)!) ?? 0;
        if (totalSecs > 0) {
          final m = totalSecs ~/ 60;
          final s = totalSecs % 60;
          duration = '$m:${s.toString().padLeft(2, '0')}';
        }
      }

      // 1. KVS Player flashvars config extraction
      final kvsMatch = RegExp(r'var\s+[a-zA-Z0-9_]+\s*=\s*\{([^;]+video_id[^;]+)\};', dotAll: true).firstMatch(html);
      if (kvsMatch != null) {
        final cfg = kvsMatch.group(1)!;

        // Title from config
        final tMatch = RegExp(r"video_title\s*:\s*['\x22]([^'\x22]+)['\x22]").firstMatch(cfg);
        if (tMatch != null && tMatch.group(1)!.isNotEmpty) {
          title = tMatch.group(1)!;
        }

        // Models / Uploader
        final mMatch = RegExp(r"video_models\s*:\s*['\x22]([^'\x22]+)['\x22]").firstMatch(cfg);
        if (mMatch != null && mMatch.group(1)!.isNotEmpty) {
          uploader = mMatch.group(1)!;
        }

        // Categories
        final cMatch = RegExp(r"video_categories\s*:\s*['\x22]([^'\x22]+)['\x22]").firstMatch(cfg);
        if (cMatch != null && cMatch.group(1)!.isNotEmpty) {
          final rawCats = cMatch.group(1)!.split(RegExp(r',\s*'));
          for (final c in rawCats) {
            if (c.trim().isNotEmpty) categories.add(c.trim());
          }
        }

        // Tags
        final tagMatch = RegExp(r"video_tags\s*:\s*['\x22]([^'\x22]+)['\x22]").firstMatch(cfg);
        if (tagMatch != null && tagMatch.group(1)!.isNotEmpty) {
          final rawTags = tagMatch.group(1)!.split(RegExp(r',\s*'));
          for (final tg in rawTags) {
            if (tg.trim().isNotEmpty) tags.add(tg.trim());
          }
        }

        // Base quality: video_url & video_url_text
        final u0Match = RegExp(r"video_url\s*:\s*['\x22]([^'\x22]+)['\x22]").firstMatch(cfg);
        final t0Match = RegExp(r"video_url_text\s*:\s*['\x22]([^'\x22]+)['\x22]").firstMatch(cfg);
        if (u0Match != null) {
          final u0 = u0Match.group(1)!;
          if (_isValidStreamUrl(u0)) {
            final lbl = t0Match?.group(1) ?? '360p';
            qualities[lbl] = u0;
          }
        }

        // Alt qualities: video_alt_url, video_alt_url2, video_alt_url3, ...
        for (int i = 1; i <= 9; i++) {
          final suffix = i == 1 ? '' : '$i';
          final uMatch = RegExp("""video_alt_url$suffix\\s*:\\s*['"]([^'"]+)['"]""").firstMatch(cfg);
          final altTMatch = RegExp("""video_alt_url$suffix\\_text\\s*:\\s*['"]([^'"]+)['"]""").firstMatch(cfg);
          final redirMatch = RegExp('video_alt_url$suffix\\_redirect\\s*:\\s*1').firstMatch(cfg);

          if (uMatch != null && redirMatch == null) {
            final u = uMatch.group(1)!;
            if (_isValidStreamUrl(u)) {
              final lbl = altTMatch?.group(1) ?? 'Quality $i';
              qualities[lbl] = u;
            }
          }
        }
      }

      // 2. Schema.org JSON-LD VideoObject Fallback
      if (qualities.isEmpty) {
        final jsonLdMatch = RegExp(
          r'\{"@context":\s*"https?://schema.org",\s*"@type":\s*"VideoObject"[^\}]+\}',
          dotAll: true,
        ).firstMatch(html);
        if (jsonLdMatch != null) {
          try {
            final data = jsonDecode(jsonLdMatch.group(0)!);
            if (data is Map) {
              if (title.isEmpty && data['name'] != null) {
                title = data['name'].toString();
              }
              if (description.isEmpty && data['description'] != null) {
                description = data['description'].toString();
              }
              if (data['contentUrl'] != null) {
                final cUrl = data['contentUrl'].toString();
                if (_isValidStreamUrl(cUrl)) {
                  qualities['720p HD'] = cUrl;
                }
              }
            }
          } catch (_) {}
        }
      }

      // 3. Fallback direct regex scan for get_file MP4s
      if (qualities.isEmpty) {
        final fileMatches = RegExp(r"https://pimpbunny\.com/get_file/[^'\x22\s]+\.mp4[^'\x22\s]*").allMatches(html);
        for (final fm in fileMatches) {
          final u = fm.group(0)!;
          if (_isValidStreamUrl(u)) {
            if (u.contains('1080p')) {
              qualities['1080p'] = u;
            } else if (u.contains('720p')) {
              qualities['720p'] = u;
            } else if (u.contains('480p')) {
              qualities['480p'] = u;
            } else if (u.contains('360p')) {
              qualities['360p'] = u;
            } else if (!qualities.containsKey('Direct Stream')) {
              qualities['Direct Stream'] = u;
            }
          }
        }
      }

      // 3b. Server-side fallback: the device could not read the watch page
      //     (ISP block / Cloudflare challenge). Ask the Go engine, which returns
      //     the direct CDN URL and the same-host relay URL.
      if (qualities.isEmpty) {
        final serverRes = await _serverResolve(video);
        if (serverRes != null) {
          if (serverRes.qualities != null) qualities.addAll(serverRes.qualities!);
          if (qualities.isEmpty && serverRes.hasDirectStream) {
            qualities['HD (Server)'] = serverRes.extractedMp4Url!;
          }
          if (qualities.isEmpty && serverRes.hasRelayStream) {
            qualities['HD (Relay)'] = serverRes.relayUrl!;
          }
          if ((serverRes.title ?? '').trim().isNotEmpty) {
            title = serverRes.title!.trim();
          }
          if ((serverRes.thumbnailUrl ?? '').trim().isNotEmpty) {
            posterUrl = serverRes.thumbnailUrl!.trim();
          }
          if ((serverRes.duration ?? '').trim().isNotEmpty) {
            duration = serverRes.duration!.trim();
          }
        }
      }

      // Direct PimpBunny CDN URLs are IP-bound and return HTTP 403 when streamed
      // directly on mobile devices/players. The Go same-host relay (/api/pb-stream)
      // streams using the server IP and succeeds 100% reliably. We prioritize the
      // relay URLs directly for instant, error-free playback!
      final relayQualities = <String, String>{};
      for (final qKey in qualities.keys) {
        relayQualities[qKey] = BackendExtractorService.buildPimpBunnyRelayUrl(video.url, quality: qKey);
      }
      if (relayQualities.isEmpty) {
        relayQualities['1080p'] = BackendExtractorService.buildPimpBunnyRelayUrl(video.url, quality: '1080p');
        relayQualities['720p'] = BackendExtractorService.buildPimpBunnyRelayUrl(video.url, quality: '720p');
      }

      final String bestQualityLabel = qualities.containsKey('1080p')
          ? '1080p'
          : qualities.containsKey('720p')
              ? '720p'
              : (qualities.isNotEmpty ? qualities.keys.first : '1080p');

      final String relayPrimary = BackendExtractorService.buildPimpBunnyRelayUrl(
        video.url,
        quality: bestQualityLabel,
      );

      _relayUrls[video.url] = relayPrimary;

      // Warm up Go server cache in background so initial buffer is instant
      unawaited(_serverResolve(video));

      // 4. Parse related videos
      final related = _parseVideoCards(html)
          .where((v) => v.id != video.id)
          .take(30)
          .toList();

      final detail = PimpbunnyVideoDetail(
        video: video.copyWith(
          title: title.isNotEmpty ? title : video.title,
          uploader: uploader.isNotEmpty ? uploader : video.uploader,
          posterUrl: posterUrl.isNotEmpty ? posterUrl : video.posterUrl,
          duration: duration.isNotEmpty ? duration : video.duration,
          views: views.isNotEmpty ? views : video.views,
          rating: rating.isNotEmpty ? rating : video.rating,
          directStreamUrl: relayPrimary,
          qualities: relayQualities,
          categories: categories.isNotEmpty ? categories : video.categories,
          tags: tags.isNotEmpty ? tags : video.tags,
        ),
        streamUrl: relayPrimary,
        qualities: relayQualities,
        description: description,
        uploader: uploader,
        views: views,
        rating: rating,
        duration: duration,
        tags: tags,
        categories: categories,
        relatedVideos: related,
      );

      _detailCache[video.url] = _PimpbunnyCacheEntry(detail);
      return detail;
    } catch (e) {
      debugPrint("Error fetching PimpBunny video detail: $e");
    }
    // Last chance: the device scrape blew up entirely â€” build the detail from
    // the Go engine so the screen still offers a playable stream.
    return await _buildDetailFromServer(video);
  }

  /// Asks the Go engine (`/api/pimpbunny/extract`) to resolve a watch page.
  /// Returns the direct CDN URL, the same-host relay URL and every quality.
  Future<ExtractionResult?> _serverResolve(PimpbunnyVideoItem video) async {
    try {
      final res = await BackendExtractorService.extractPimpBunnyRelay(video.url);
      if (res.relayUrl != null && res.relayUrl!.isNotEmpty) {
        _relayUrls[video.url] = res.relayUrl!;
      }
      if (!res.success) return null;
      if (!res.hasDirectStream && !res.hasRelayStream) return null;
      return res;
    } catch (e) {
      debugPrint("PimpBunny Go server extraction failed: $e");
      return null;
    }
  }

  /// Builds a playable detail object purely from the Go engine response.
  ///
  /// PimpBunny CDN tokens are IP-bound, so a URL extracted by the server is
  /// normally rejected (HTTP 403) on the device. When the server also supplies a
  /// same-host relay, the relay becomes the primary stream and each quality maps
  /// to its relay URL, so playback and the quality picker both keep working.
  Future<PimpbunnyVideoDetail?> _buildDetailFromServer(
    PimpbunnyVideoItem video,
  ) async {
    final res = await _serverResolve(video);
    if (res == null) return null;

    final relay = res.relayUrl;
    final hasRelay = relay != null && relay.isNotEmpty;
    final qualities = <String, String>{};
    String primary;

    if (hasRelay) {
      final relayQualities = res.relayQualities;
      if (relayQualities != null && relayQualities.isNotEmpty) {
        qualities.addAll(relayQualities);
      } else {
        qualities['HD (Relay)'] = relay;
      }
      primary = relay;
    } else {
      if (res.qualities != null) qualities.addAll(res.qualities!);
      if (res.hasDirectStream) {
        qualities.putIfAbsent('HD (Server)', () => res.extractedMp4Url!);
      }
      primary = _pickPrimaryQuality(qualities);
      if (primary.isEmpty && res.hasDirectStream) primary = res.extractedMp4Url!;
    }
    if (qualities.isEmpty || primary.isEmpty) return null;

    final detail = PimpbunnyVideoDetail(
      video: video.copyWith(
        title: (res.title ?? '').trim().isNotEmpty ? res.title!.trim() : video.title,
        posterUrl: (res.thumbnailUrl ?? '').trim().isNotEmpty
            ? res.thumbnailUrl!.trim()
            : video.posterUrl,
        duration: (res.duration ?? '').trim().isNotEmpty
            ? res.duration!.trim()
            : video.duration,
        directStreamUrl: primary,
        qualities: qualities,
      ),
      streamUrl: primary,
      qualities: qualities,
      description: '',
      uploader: video.uploader,
      views: video.views,
      rating: video.rating,
      duration: (res.duration ?? '').trim().isNotEmpty ? res.duration!.trim() : video.duration,
      relatedVideos: const [],
    );

    _detailCache[video.url] = _PimpbunnyCacheEntry(detail);
    return detail;
  }

  /// Picks the best available rendition (1080p -> 720p -> 480p -> first).
  static String _pickPrimaryQuality(Map<String, String> qualities) {
    for (final preferred in const ['1080p', '720p', '480p', '360p']) {
      final direct = qualities[preferred];
      if (direct != null && direct.isNotEmpty) return direct;
    }
    for (final entry in qualities.entries) {
      if (entry.key.contains('1080') && entry.value.isNotEmpty) return entry.value;
    }
    for (final entry in qualities.entries) {
      if (entry.key.contains('720') && entry.value.isNotEmpty) return entry.value;
    }
    return qualities.values.firstWhere(
      (value) => value.isNotEmpty,
      orElse: () => '',
    );
  }

  bool _isValidStreamUrl(String url) {
    if (url.isEmpty) return false;
    if (url.contains('upgrade=true') || url.contains('/upgrade/')) return false;
    return url.contains('.mp4') || url.contains('.m3u8') || url.contains('/get_file/');
  }

  // â”€â”€ 5. IN-APP PLAYBACK & LINK SAVING â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€

  /// Seamless one-click player launcher
  Future<void> playVideo(
    BuildContext context, {
    required PimpbunnyVideoItem video,
    String? chosenQuality,
    List<PimpbunnyVideoItem>? playlist,
    int playlistIndex = 0,
  }) async {
    String effectiveStream = video.directStreamUrl;
    Map<String, String> qualities =
        Map<String, String>.from(video.qualities ?? const {});

    if (effectiveStream.isEmpty || qualities.isEmpty) {
      final messenger = ScaffoldMessenger.maybeOf(context);
      messenger?.showSnackBar(
        const SnackBar(
          content: Row(
            children: [
              SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.white,
                ),
              ),
              SizedBox(width: 12),
              Expanded(child: Text('Resolving PimpBunny HD stream…')),
            ],
          ),
          duration: Duration(minutes: 2),
          behavior: SnackBarBehavior.floating,
        ),
      );

      try {
        final detail = await fetchVideoDetail(video);
        if (detail != null && detail.hasDirectStream) {
          effectiveStream = detail.streamUrl;
          qualities = Map<String, String>.from(detail.qualities);
        }
      } finally {
        messenger?.hideCurrentSnackBar();
      }
    }

    if (chosenQuality != null && qualities.containsKey(chosenQuality)) {
      effectiveStream = qualities[chosenQuality]!;
    }

    // Ensure effectiveStream and qualities use the fast same-host relay directly (bypasses 403 on direct playback)
    if (!effectiveStream.contains('/api/pb-stream')) {
      final cached = _relayUrls[video.url];
      if (cached != null && cached.isNotEmpty) {
        effectiveStream = cached;
      } else {
        effectiveStream = BackendExtractorService.buildPimpBunnyRelayUrl(video.url);
      }
    }

    final safeQualities = <String, String>{};
    qualities.forEach((k, v) {
      if (v.contains('/api/pb-stream')) {
        safeQualities[k] = v;
      } else {
        safeQualities[k] = BackendExtractorService.buildPimpBunnyRelayUrl(video.url, quality: k);
      }
    });
    if (safeQualities.isEmpty) {
      safeQualities['1080p'] = BackendExtractorService.buildPimpBunnyRelayUrl(video.url, quality: '1080p');
      safeQualities['720p'] = BackendExtractorService.buildPimpBunnyRelayUrl(video.url, quality: '720p');
    }

    // 2. Build Playable LinkModel
    if (!context.mounted) return;
    final auth = Provider.of<AuthProvider>(context, listen: false);
    final userId = auth.userModel.uid;

    final link = video.toLinkModel(
      userId,
      streamUrl: effectiveStream.isNotEmpty ? effectiveStream : video.url,
      description: 'PimpBunny • ${video.duration} • ${video.views}',
    );

    // 3. Record in Watch History (temporary — PimpBunny streams expire).
    WatchHistoryService.savePosition(link.id, 0, link: link, isTemp: true);

    // 4. Build playlist of LinkModels if available
    final List<LinkModel>? playlistLinks = playlist
        ?.map((p) => p.toLinkModel(userId))
        .toList();

    var index = playlistIndex;
    if (playlist != null && playlist.isNotEmpty) {
      final found = playlist.indexWhere((p) => p.url == video.url);
      if (found >= 0) index = found;
    }
    if (playlistLinks != null && (index < 0 || index >= playlistLinks.length)) {
      index = 0;
    }

    // 5. Navigate to VideoPlayerScreen with the resolved stream + quality map
    if (!context.mounted) return;
    Navigator.push(
      context,
      VideoPlayerScreen.route(
        link: link,
        playlist: playlistLinks,
        playlistIndex: index,
        isTempPlayback: true,
        initialQualities: safeQualities.isNotEmpty
            ? Map<String, String>.from(safeQualities)
            : null,
      ),
    );
  }

  /// Save video to local Saved Links
  Future<bool> saveToSavedLinks(BuildContext context, PimpbunnyVideoItem video) async {
    try {
      final linkProv = Provider.of<LinkProvider>(context, listen: false);
      if (!context.mounted) return false;
    final auth = Provider.of<AuthProvider>(context, listen: false);
      final userId = auth.userModel.uid;

      final link = video.toLinkModel(userId);
      final success = await linkProv.addLink(link);

      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              success ? "Saved to your Links library!" : "Video is already in library",
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            backgroundColor: success ? const Color(0xFF10B981) : const Color(0xFF3B82F6),
            duration: const Duration(seconds: 2),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
      return success;
    } catch (e) {
      debugPrint("Error saving PimpBunny video: $e");
      return false;
    }
  }

  /// Launch external browser URL
  Future<void> openExternalUrl(String url) async {
    try {
      final uri = Uri.parse(url);
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
      }
    } catch (e) {
      debugPrint("Could not open PimpBunny external URL: $e");
    }
  }
}


