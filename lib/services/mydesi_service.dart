import 'dart:async';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:html/parser.dart' as html_parser;
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../models/mydesi_model.dart';
import '../models/link_model.dart';
import '../providers/auth_provider.dart';
import '../providers/link_provider.dart';
import '../utils/constants.dart';
import '../views/player/video_player_screen.dart';
import 'backend_extractor_service.dart';
import 'plugin_service.dart';
import 'watch_history_service.dart';

/// Central Core Service for Mydesi Video Scraping, Direct Go-Engine Stream Extraction & Playback
/// Supports mydesi.net and p4455.com (Mydesi network) domains
class MydesiService {
  static final MydesiService instance = MydesiService._internal();
  MydesiService._internal();

  static const String pluginId = 'com.community.mydesi';
  static const String defaultBaseUrl = 'https://p4455.com';

  static const List<String> supportedDomains = [
    'p4455.com',
    'www.p4455.com',
    'mydesi.net',
    'www.mydesi.net',
  ];

  static const Map<String, String> requestHeaders = {
    'User-Agent':
        'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36',
    'Referer': 'https://p4455.com/',
    'Accept':
        'text/html,application/xhtml+xml,application/xml;q=0.9,image/avif,image/webp,*/*;q=0.8',
    'Accept-Language': 'en-US,en;q=0.9',
  };

  /// Cleanly cleans & strips any HTML entities or JSON fragments from extracted stream URLs
  static String? sanitizeStreamUrl(String raw) {
    var clean = raw.trim();
    if (clean.contains('&quot;')) clean = clean.split('&quot;').first;
    if (clean.contains('&amp;')) clean = clean.split('&amp;').first;
    if (clean.contains('"')) clean = clean.split('"').first;
    if (clean.contains("'")) clean = clean.split("'").first;
    if (clean.contains('}')) clean = clean.split('}').first;
    if (clean.contains(']')) clean = clean.split(']').first;
    clean = clean.trim();
    if (clean.startsWith('http') &&
        (clean.contains('.mp4') || clean.contains('.m3u8')) &&
        !clean.contains('/ads/') &&
        !clean.contains('trailer')) {
      return clean;
    }
    return null;
  }

  // In-memory response cache for lightning-fast (0ms) category navigation & smooth scrolling
  final Map<String, List<MydesiVideoItem>> _videoCache = {};
  final Map<String, DateTime> _cacheTimestamps = {};
  static const Duration _cacheDuration = Duration(minutes: 10);

  /// Clears in-memory video cache
  void clearCache() {
    _videoCache.clear();
    _cacheTimestamps.clear();
  }

  /// Check whether Mydesi plugin is installed in PluginService
  bool isInstalled() {
    return PluginService.instance.installedPlugins
        .any((p) => (p.id == pluginId || p.id.contains('mydesi')) && p.isInstalled);
  }

  /// Resolves a given URL to the plugin's base domain (handles p4455.com mirrors)
  String _resolveBase(String? url) {
    if (url == null || url.isEmpty) return defaultBaseUrl;
    final clean = url.startsWith('http') ? url : '$defaultBaseUrl$url';
    for (final d in supportedDomains) {
      if (clean.contains(d)) {
        final uri = Uri.parse(clean);
        return '${uri.scheme}://${uri.host}';
      }
    }
    return defaultBaseUrl;
  }

  // ── 1. VIDEO CATALOG & FILTERED LISTING ───────────────────────────────────

  /// Fetches videos list with pagination, category or tag with smart caching
  Future<List<MydesiVideoItem>> fetchVideos({
    int page = 1,
    String? categorySlug,
    String? tagSlug,
    String? customUrl,
    bool refresh = false,
  }) async {
    String endpointUrl;

    if (customUrl != null && customUrl.isNotEmpty) {
      endpointUrl = customUrl.startsWith('http')
          ? customUrl
          : '$defaultBaseUrl$customUrl';
      if (page > 1 && !endpointUrl.contains('/page/')) {
        endpointUrl = '$endpointUrl/page/$page/';
      }
    } else if (tagSlug != null && tagSlug.isNotEmpty) {
      final cleanTag = tagSlug.replaceAll('/tag/', '').replaceAll('/', '').trim();
      endpointUrl = page == 1
          ? '$defaultBaseUrl/tag/$cleanTag/'
          : '$defaultBaseUrl/tag/$cleanTag/page/$page/';
    } else if (categorySlug != null && categorySlug.isNotEmpty) {
      final cleanSlug = categorySlug.replaceAll('/category/', '').replaceAll('/', '').trim();
      if (cleanSlug.isEmpty || cleanSlug == 'all') {
        endpointUrl = page == 1
            ? '$defaultBaseUrl/'
            : '$defaultBaseUrl/page/$page/';
      } else {
        endpointUrl = page == 1
            ? '$defaultBaseUrl/$cleanSlug/'
            : '$defaultBaseUrl/$cleanSlug/page/$page/';
      }
    } else {
      endpointUrl = page == 1
          ? '$defaultBaseUrl/'
          : '$defaultBaseUrl/page/$page/';
    }

    final cacheKey = 'cat_${endpointUrl}_p$page';
    if (!refresh && _videoCache.containsKey(cacheKey)) {
      final cachedTime = _cacheTimestamps[cacheKey];
      if (cachedTime != null && DateTime.now().difference(cachedTime) < _cacheDuration) {
        return List<MydesiVideoItem>.from(_videoCache[cacheKey]!);
      }
    }

    try {
      final res = await http
          .get(Uri.parse(endpointUrl), headers: requestHeaders)
          .timeout(const Duration(seconds: 12));

      if (res.statusCode == 200) {
        final items = _parseVideoCards(res.body);
        if (items.isNotEmpty) {
          _videoCache[cacheKey] = items;
          _cacheTimestamps[cacheKey] = DateTime.now();
        }
        return items;
      } else {
        debugPrint("Mydesi fetchVideos failed status: ${res.statusCode} for $endpointUrl");
      }
    } catch (e) {
      debugPrint("MydesiService fetchVideos error: $e");
      if (_videoCache.containsKey(cacheKey)) {
        return List<MydesiVideoItem>.from(_videoCache[cacheKey]!);
      }
    }
    return [];
  }

  // ── 2. SEARCH VIDEOS ───────────────────────────────────────────────────────

  /// Searches Mydesi by query keyword with fast response caching
  Future<List<MydesiVideoItem>> searchVideos(
    String query, {
    int page = 1,
    bool refresh = false,
  }) async {
    final cleanQuery = query.trim();
    if (cleanQuery.isEmpty) return [];

    final encoded = Uri.encodeComponent(cleanQuery);
    final endpointUrl = page == 1
        ? '$defaultBaseUrl/?s=$encoded'
        : '$defaultBaseUrl/page/$page/?s=$encoded';

    final cacheKey = 'search_${cleanQuery.toLowerCase()}_p$page';
    if (!refresh && _videoCache.containsKey(cacheKey)) {
      final cachedTime = _cacheTimestamps[cacheKey];
      if (cachedTime != null && DateTime.now().difference(cachedTime) < _cacheDuration) {
        return List<MydesiVideoItem>.from(_videoCache[cacheKey]!);
      }
    }

    try {
      final res = await http
          .get(Uri.parse(endpointUrl), headers: requestHeaders)
          .timeout(const Duration(seconds: 12));

      if (res.statusCode == 200) {
        final items = _parseVideoCards(res.body);
        if (items.isNotEmpty) {
          _videoCache[cacheKey] = items;
          _cacheTimestamps[cacheKey] = DateTime.now();
        }
        return items;
      }
    } catch (e) {
      debugPrint("MydesiService searchVideos error: $e");
      if (_videoCache.containsKey(cacheKey)) {
        return List<MydesiVideoItem>.from(_videoCache[cacheKey]!);
      }
    }
    return [];
  }

  // ── 3. HTML PARSER FOR VIDEO CARDS ─────────────────────────────────────────

  List<MydesiVideoItem> _parseVideoCards(String htmlBody) {
    final List<MydesiVideoItem> items = [];
    final document = html_parser.parse(htmlBody);

    // Target the video blocks
    final cards = document.querySelectorAll('.video-block, .thumb-block, div[data-post-id], .post-item, .movie-item, article');

    for (final card in cards) {
      try {
        final id = card.attributes['data-post-id']?.trim() ?? '';

        // 1. Link & URL
        final linkElem = card.querySelector('a.thumb') ??
            card.querySelector('a.infos') ??
            card.querySelector('a[href]');
        if (linkElem == null) continue;

        String postUrl = linkElem.attributes['href']?.trim() ?? '';
        if (postUrl.isEmpty) continue;
        if (!postUrl.startsWith('http')) {
          postUrl = '$defaultBaseUrl$postUrl';
        }

        // Avoid non-video links
        if (postUrl.contains('/category/') ||
            postUrl.contains('/tag/') ||
            postUrl.contains('/page/') ||
            postUrl == defaultBaseUrl ||
            postUrl == '$defaultBaseUrl/') {
          continue;
        }

        // 2. Title
        final titleElem = card.querySelector('span.title') ??
            card.querySelector('.infos') ??
            card.querySelector('h2') ??
            card.querySelector('h3') ??
            card.querySelector('h1');
        String title = titleElem?.text.trim() ?? '';
        if (title.isEmpty) {
          title = linkElem.attributes['title']?.trim() ?? '';
        }
        title = title.replaceAll(RegExp(r'\s*[-|–]\s*(?:Mydesi|Watch Free.*)$'), '').trim();
        if (title.isEmpty) title = 'Mydesi Video';

        // 3. Thumbnail Image
        final imgElem = card.querySelector('img.video-img') ?? card.querySelector('img');
        String thumbUrl = '';
        if (imgElem != null) {
          thumbUrl = imgElem.attributes['data-src'] ??
              imgElem.attributes['src'] ??
              imgElem.attributes['data-original'] ??
              imgElem.attributes['data-lazy-src'] ??
              '';
          if (thumbUrl.startsWith('data:') && imgElem.attributes['data-srcset'] != null) {
            thumbUrl = imgElem.attributes['data-srcset']!.split(',').first.trim().split(' ').first;
          }
        }

        // 4. Views & Duration
        final viewsElem = card.querySelector('.views-number') ?? card.querySelector('.views');
        String views = viewsElem?.text.trim() ?? '';

        final durationElem = card.querySelector('.duration');
        String duration = durationElem?.text.trim() ?? '';

        items.add(MydesiVideoItem(
          id: id.isNotEmpty ? id : postUrl.hashCode.abs().toString(),
          title: title,
          url: postUrl,
          posterUrl: thumbUrl,
          duration: duration,
          views: views,
          quality: 'HD',
        ));
      } catch (e) {
        debugPrint("Error parsing Mydesi video card: $e");
      }
    }

    // Fallback: Regex parser if DOM parser found 0 cards
    if (items.isEmpty) {
      final blockRegex = RegExp(
        r'data-post-id="(\d+)"[^>]*>.*?href="(https?://[^"?#]+/[^"?#]+/)"[^>]*>.*?(?:data-src|src)="([^"]+)".*?<(?:span class="title"|h[1-3])>([^<]+)</(?:span|h[1-3])>',
        dotAll: true,
      );
      for (final match in blockRegex.allMatches(htmlBody)) {
        final id = match.group(1) ?? '';
        final postUrl = match.group(2) ?? '';
        final thumb = match.group(3) ?? '';
        final title = (match.group(4) ?? 'Mydesi Video').trim();

        items.add(MydesiVideoItem(
          id: id.isNotEmpty ? id : postUrl.hashCode.abs().toString(),
          title: title,
          url: postUrl,
          posterUrl: thumb,
          quality: 'HD',
        ));
      }
    }

    return items;
  }

  // ── 4. VIDEO DETAIL & STREAM EXTRACTION ────────────────────────────────────

  /// Fetches video details, direct stream URL and related videos
  Future<MydesiVideoDetail?> fetchVideoDetail(MydesiVideoItem video) async {
    final pageUrl = video.url;
    final baseUrl = _resolveBase(pageUrl);
    String streamUrl = video.directStreamUrl;
    String title = video.title;
    String posterUrl = video.posterUrl;
    String duration = video.duration;
    String views = video.views;
    String description = '';
    String uploadDate = '';
    final List<String> tags = [];
    final List<String> categories = [];
    final List<MydesiVideoItem> related = [];

    // 1. Try Go backend extraction directly (fastest path)
    try {
      final goRes = await BackendExtractorService.extract(pageUrl)
          .timeout(const Duration(seconds: 4));
      if (goRes.success && goRes.extractedMp4Url != null && goRes.extractedMp4Url!.isNotEmpty) {
        streamUrl = goRes.extractedMp4Url!;
        if (goRes.title != null && goRes.title!.isNotEmpty && goRes.title != "Invalid URL") {
          title = goRes.title!;
        }
        if (goRes.thumbnailUrl != null && goRes.thumbnailUrl!.isNotEmpty) {
          posterUrl = goRes.thumbnailUrl!;
        }
      }
    } catch (e) {
      debugPrint("Go server extraction note for Mydesi: $e");
    }

    // 2. Fetch page HTML for metadata, tags, and related videos
    try {
      final res = await http
          .get(Uri.parse(pageUrl), headers: requestHeaders)
          .timeout(const Duration(seconds: 14));

      if (res.statusCode == 200) {
        final document = html_parser.parse(res.body);

        // Direct Stream Detection if Go server was bypassed
        if (streamUrl.isEmpty) {
          // Check 1: player element data-src
          final playerElem = document.querySelector('#player, .player-box [data-src], [data-src*=".mp4"]');
          if (playerElem != null) {
            final cand = sanitizeStreamUrl(playerElem.attributes['data-src'] ?? '');
            if (cand != null) streamUrl = cand;
          }

          // Check 2: data-sources JSON attribute
          if (streamUrl.isEmpty) {
            final sourcesElem = document.querySelector('[data-sources]');
            if (sourcesElem != null) {
              final rawSources = (sourcesElem.attributes['data-sources'] ?? '').replaceAll('&quot;', '"');
              final match = RegExp(r'''https?://[^"'\s<>]+\.(?:mp4|m3u8)[^"'\s<>]*''', caseSensitive: false).firstMatch(rawSources);
              if (match != null) {
                final cand = sanitizeStreamUrl(match.group(0) ?? '');
                if (cand != null) streamUrl = cand;
              }
            }
          }

          // Source tag
          if (streamUrl.isEmpty) {
            final source = document.querySelector('source[src]');
            if (source != null) {
              final cand = sanitizeStreamUrl(source.attributes['src'] ?? '');
              if (cand != null) streamUrl = cand;
            }
          }
          // Video tag
          if (streamUrl.isEmpty) {
            final videoElem = document.querySelector('video[src]');
            if (videoElem != null) {
              final cand = sanitizeStreamUrl(videoElem.attributes['src'] ?? '');
              if (cand != null) streamUrl = cand;
            }
          }
          // Regex in body
          if (streamUrl.isEmpty) {
            final pvtMatch = RegExp(r'https?://[^\s"<>]+?\.mp4[^\s"<>]*').firstMatch(res.body);
            if (pvtMatch != null) {
              final cand = sanitizeStreamUrl(pvtMatch.group(0) ?? '');
              if (cand != null) streamUrl = cand;
            }
          }

          // Route stream through CF Worker proxy with Referer so it won't 403 Forbidden!
          if (streamUrl.isNotEmpty) {
            streamUrl = BackendExtractorService.getProxiedStreamUrl(streamUrl, referer: baseUrl);
          }
        }

        // Poster image
        if (posterUrl.isEmpty) {
          final posterMatch = RegExp(r'posterImage\s*:\s*"([^"]+)"').firstMatch(res.body);
          if (posterMatch != null) {
            posterUrl = posterMatch.group(1) ?? '';
          }
          if (posterUrl.isEmpty) {
            final ogImage = document.querySelector('meta[property="og:image"]');
            if (ogImage != null) {
              posterUrl = ogImage.attributes['content']?.trim() ?? '';
            }
          }
        }

        // Metadata extraction (Title, Duration, Views, UploadDate, Description)
        if (title.isEmpty || title == 'Mydesi Video') {
          final h1 = document.querySelector('h1.entry-title, h1')?.text.trim() ?? '';
          final ogTitle = document.querySelector('meta[property="og:title"]')?.attributes['content']?.trim() ?? '';
          final rawTitle = h1.isNotEmpty ? h1 : ogTitle;
          if (rawTitle.isNotEmpty) {
            title = rawTitle.replaceAll(RegExp(r'\s*[-|–]\s*(?:Mydesi|Watch Free.*)$', caseSensitive: false), '').trim();
          }
        }
        if (duration.isEmpty) {
          duration = document.querySelector('.duration, meta[itemprop="duration"]')?.text.trim() ??
              document.querySelector('meta[itemprop="duration"]')?.attributes['content']?.trim() ??
              '';
        }
        if (views.isEmpty) {
          views = document.querySelector('.views-number, .views')?.text.trim() ??
              document.querySelector('meta[itemprop="interactionCount"]')?.attributes['content']?.trim() ??
              '';
        }
        if (uploadDate.isEmpty) {
          uploadDate = document.querySelector('meta[itemprop="uploadDate"]')?.attributes['content']?.trim() ??
              document.querySelector('time, .date, .entry-date')?.text.trim() ??
              '';
          if (uploadDate.contains('T')) {
            uploadDate = uploadDate.split('T').first;
          }
        }
        if (description.isEmpty) {
          description = document.querySelector('meta[property="og:description"]')?.attributes['content']?.trim() ??
              document.querySelector('.video-description, .entry-content p')?.text.trim() ??
              '';
        }

        // Tags
        final tagElements = document.querySelectorAll('.tags-list a, .video-tags a, a[href*="/tag/"]');
        for (final t in tagElements) {
          final tagText = t.text.trim();
          if (tagText.isNotEmpty && !tags.contains(tagText)) {
            tags.add(tagText);
          }
        }

        // Categories
        final catElements = document.querySelectorAll('.categories a, a[href*="/category/"]');
        for (final c in catElements) {
          final catText = c.text.trim();
          if (catText.isNotEmpty && !categories.contains(catText)) {
            categories.add(catText);
          }
        }

        // Related Videos
        related.addAll(_parseVideoCards(res.body));
        related.removeWhere((v) => v.url == video.url);
      }
    } catch (e) {
      debugPrint("MydesiService fetchVideoDetail HTML parse error: $e");
    }

    final videoItem = video.copyWith(
      title: title,
      posterUrl: posterUrl,
      duration: duration,
      views: views,
      directStreamUrl: streamUrl,
      tags: tags.isNotEmpty ? tags : video.tags,
      categories: categories.isNotEmpty ? categories : video.categories,
    );

    return MydesiVideoDetail(
      video: videoItem,
      streamUrl: streamUrl,
      description: description,
      uploadDate: uploadDate,
      tags: tags,
      categories: categories,
      relatedVideos: related,
    );
  }

  // ── 5. CURATED CATEGORIES LISTING ──────────────────────────────────────────

  List<MydesiCategory> getCategories() {
    return const [
      MydesiCategory(slug: '', title: 'All / Latest', url: '$defaultBaseUrl/'),
      MydesiCategory(slug: 'latest', title: 'Latest Videos', url: '$defaultBaseUrl/latest/'),
      MydesiCategory(slug: 'indian', title: 'Indian', url: '$defaultBaseUrl/indian/'),
      MydesiCategory(slug: 'desi', title: 'Desi', url: '$defaultBaseUrl/desi/'),
      MydesiCategory(slug: 'bhabhi', title: 'Bhabhi', url: '$defaultBaseUrl/?s=bhabhi'),
      MydesiCategory(slug: 'exclusive', title: 'Exclusive', url: '$defaultBaseUrl/exclusive/'),
      MydesiCategory(slug: 'aunty', title: 'Aunty', url: '$defaultBaseUrl/?s=aunty'),
      MydesiCategory(slug: 'hardcore', title: 'Hardcore', url: '$defaultBaseUrl/hardcore/'),
      MydesiCategory(slug: 'blowjob', title: 'Blowjob', url: '$defaultBaseUrl/blowjob/'),
      MydesiCategory(slug: 'threesome', title: 'Threesome', url: '$defaultBaseUrl/threesome/'),
      MydesiCategory(slug: 'celebrity', title: 'Celebrity', url: '$defaultBaseUrl/celebrity/'),
      MydesiCategory(slug: 'public', title: 'Public', url: '$defaultBaseUrl/public/'),
      MydesiCategory(slug: 'others', title: 'Others', url: '$defaultBaseUrl/others/'),
    ];
  }

  // ── 6. DIRECT PLAYBACK VIA GO SERVER ────────────────────────────────────────

  /// Lightning-fast client-side resolver (0.5 - 1.0 second response)
  Future<String?> resolveStreamFast(MydesiVideoItem video) async {
    try {
      // ⚡ Zero-latency path: already have a direct stream URL
      if (video.directStreamUrl.isNotEmpty &&
          (video.directStreamUrl.contains('.mp4') || video.directStreamUrl.contains('.m3u8')) &&
          !video.directStreamUrl.contains('/ads/')) {
        final baseUrl = _resolveBase(video.url);
        return BackendExtractorService.getProxiedStreamUrl(
          video.directStreamUrl,
          referer: baseUrl,
        );
      }

      final baseUrl = _resolveBase(video.url);
      final headers = {
        'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36',
        'Referer': baseUrl,
      };

      // Race direct fetch with Cloudflare Worker proxy for fastest response
      final Completer<String> bodyCompleter = Completer<String>();
      int pending = 2;

      void onBody(String body) {
        if (!bodyCompleter.isCompleted) {
          if (body.isNotEmpty && body.length > 500) {
            bodyCompleter.complete(body);
          } else {
            pending--;
            if (pending <= 0) bodyCompleter.complete('');
          }
        }
      }

      // Candidate 1: Direct fetch
      http.get(Uri.parse(video.url), headers: headers)
          .then((r) => onBody(r.statusCode == 200 ? r.body : ''))
          .catchError((_) => onBody(''));

      // Candidate 2: Cloudflare Worker proxy (bypasses ISP blocks)
      final proxyUrl = '${AppConstants.cfWorkerProxyBase}${Uri.encodeComponent(video.url)}&referer=${Uri.encodeComponent(baseUrl)}';
      http.get(Uri.parse(proxyUrl), headers: headers)
          .then((r) => onBody(r.statusCode == 200 ? r.body : ''))
          .catchError((_) => onBody(''));

      final htmlBody = await bodyCompleter.future.timeout(
        const Duration(seconds: 8),
        onTimeout: () => '',
      );

      if (htmlBody.isNotEmpty) {
        final baseUrl = _resolveBase(video.url);

        // Check 1: player element data-src (e.g. data-src="https://server30.myd-cdn.com/1245642.mp4")
        final dataSrcMatch = RegExp(r'''data-src=["']([^"']+)["']''', caseSensitive: false).firstMatch(htmlBody);
        if (dataSrcMatch != null) {
          final cand = sanitizeStreamUrl(dataSrcMatch.group(1) ?? '');
          if (cand != null) {
            return BackendExtractorService.getProxiedStreamUrl(cand, referer: baseUrl);
          }
        }

        // Check 2: data-sources JSON attribute
        final dataSourcesMatch = RegExp(r'''data-sources=["']([^"']+)["']''', caseSensitive: false).firstMatch(htmlBody);
        if (dataSourcesMatch != null) {
          final decoded = dataSourcesMatch.group(1)!.replaceAll('&quot;', '"');
          final m = RegExp(r'''https?://[^"'\s<>]+\.(?:mp4|m3u8)[^"'\s<>]*''', caseSensitive: false).firstMatch(decoded);
          if (m != null) {
            final cand = sanitizeStreamUrl(m.group(0) ?? '');
            if (cand != null) {
              return BackendExtractorService.getProxiedStreamUrl(cand, referer: baseUrl);
            }
          }
        }

        // Check 3: <meta itemprop="contentURL" content="..."> (Direct HD Video MP4)
        final metaMatch = RegExp(r'''<meta\s+itemprop=["']contentURL["']\s+content=["']([^"']+)["']''', caseSensitive: false).firstMatch(htmlBody);
        if (metaMatch != null) {
          final cand = sanitizeStreamUrl(metaMatch.group(1) ?? '');
          if (cand != null) {
            return BackendExtractorService.getProxiedStreamUrl(cand, referer: baseUrl);
          }
        }

        // Check 4: <source src="...video.mp4">
        final sourceMatch = RegExp(r'''<source[^>]+(?:src|data-src)=["']([^"']+\.(?:mp4|m3u8)[^"']*)["']''', caseSensitive: false).firstMatch(htmlBody);
        if (sourceMatch != null) {
          final cand = sanitizeStreamUrl(sourceMatch.group(1) ?? '');
          if (cand != null) {
            return BackendExtractorService.getProxiedStreamUrl(cand, referer: baseUrl);
          }
        }

        // Check 5: <video src="...video.mp4">
        final videoMatch = RegExp(r'''<video[^>]+(?:src|data-src)=["']([^"']+\.(?:mp4|m3u8)[^"']*)["']''', caseSensitive: false).firstMatch(htmlBody);
        if (videoMatch != null) {
          final cand = sanitizeStreamUrl(videoMatch.group(1) ?? '');
          if (cand != null) {
            return BackendExtractorService.getProxiedStreamUrl(cand, referer: baseUrl);
          }
        }

        // Check 6: generic mp4/m3u8 regex
        final pvtMatch = RegExp(r'''https?://[a-zA-Z0-9.\-_]*/[^\s"'<>]+\.(?:mp4|m3u8)[^\s"'<>]*''', caseSensitive: false).firstMatch(htmlBody);
        if (pvtMatch != null) {
          final cand = sanitizeStreamUrl(pvtMatch.group(0) ?? '');
          if (cand != null) {
            return BackendExtractorService.getProxiedStreamUrl(cand, referer: baseUrl);
          }
        }
      }
    } catch (e) {
      debugPrint("Mydesi resolveStreamFast error: $e");
    }
    return null;
  }

  /// Seamlessly extracts stream and plays in the in-app video player (Instant launch)
  Future<void> playVideo(
    BuildContext context, {
    required MydesiVideoItem video,
    MydesiVideoDetail? detail,
    List<MydesiVideoItem>? playlist,
    int playlistIndex = 0,
  }) async {
    final streamUrl = detail?.streamUrl ?? video.directStreamUrl;
    final authProv = Provider.of<AuthProvider>(context, listen: false);
    final userId = authProv.userModel.uid;

    final linkModel = video.toLinkModel(
      userId,
      streamUrl: streamUrl,
      description: detail?.description,
      uploadDate: detail?.uploadDate,
    );

    // Save to local watch history immediately
    WatchHistoryService.savePosition(
      linkModel.id,
      0,
      link: linkModel,
      isTemp: true,
    );

    // Build playlist from passed playlist OR resolved related videos
    List<LinkModel>? playerPlaylist;
    final candidatePlaylist = playlist ?? detail?.relatedVideos;
    if (candidatePlaylist != null && candidatePlaylist.isNotEmpty) {
      playerPlaylist = candidatePlaylist
          .map((item) => item.toLinkModel(userId))
          .toList();
      if (!playerPlaylist.any((p) => p.id == linkModel.id || p.originalUrl == linkModel.originalUrl)) {
        playerPlaylist.insert(playlistIndex.clamp(0, playerPlaylist.length), linkModel);
      }
    }

    // Play in VideoPlayerScreen instantly
    Navigator.push(
      context,
      VideoPlayerScreen.route(
        link: linkModel,
        playlist: playerPlaylist,
        playlistIndex: playlistIndex,
        isTempPlayback: true,
      ),
    );
  }

  // ── 7. SAVE TO LIBRARY & EXTERNAL BROWSER ───────────────────────────────────

  /// Saves Mydesi video to user's saved library
  Future<bool> saveToSavedLinks(
    BuildContext context,
    MydesiVideoItem video, {
    String? streamUrl,
  }) async {
    try {
      final authProv = Provider.of<AuthProvider>(context, listen: false);
      final linkProv = Provider.of<LinkProvider>(context, listen: false);
      final userId = authProv.userModel.uid;

      final linkModel = video.toLinkModel(
        userId,
        streamUrl: streamUrl,
      );

      await linkProv.toggleBookmarkLink(userId, linkModel);
      final isNowSaved = linkProv.isLinkSaved(userId, linkModel);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Row(
              children: [
                Icon(
                  isNowSaved ? Icons.bookmark_rounded : Icons.bookmark_border_rounded,
                  color: Colors.greenAccent,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    isNowSaved
                        ? "Saved \"${video.title}\" to Bookmarks 📌"
                        : "Removed from Bookmarks 🔖",
                  ),
                ),
              ],
            ),
            backgroundColor: const Color(0xFF1E1E2C),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
      return isNowSaved;
    } catch (e) {
      debugPrint("Error saving Mydesi video: $e");
      return false;
    }
  }

  /// Opens the source URL in device browser
  Future<void> openExternalUrl(String url) async {
    try {
      final uri = Uri.parse(url);
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
      }
    } catch (e) {
      debugPrint("Could not open external url $url: $e");
    }
  }
}
