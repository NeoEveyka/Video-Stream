import 'dart:async';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:html/parser.dart' as html_parser;
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../models/pornhub_model.dart';
import '../models/link_model.dart';
import '../providers/auth_provider.dart';
import '../providers/link_provider.dart';
import '../utils/constants.dart';
import '../views/player/video_player_screen.dart';
import 'plugin_service.dart';
import 'url_extractor_service.dart';
import 'watch_history_service.dart';

/// Central Core Service for Pornhub Video Scraping, Stream Resolution & In-App Playback
class _PornhubCacheEntry<T> {
  final T data;
  final DateTime expiresAt;
  _PornhubCacheEntry(this.data, {Duration ttl = const Duration(minutes: 6)})
      : expiresAt = DateTime.now().add(ttl);
  bool get isExpired => DateTime.now().isAfter(expiresAt);
}

class PornhubService {
  static final PornhubService instance = PornhubService._internal();
  PornhubService._internal();

  static final http.Client _client = http.Client();
  static final Map<String, _PornhubCacheEntry<List<PornhubVideoItem>>> _catalogCache = {};
  static final Map<String, _PornhubCacheEntry<PornhubVideoDetail>> _detailCache = {};

  static const String pluginId = 'com.community.pornhub';
  static const String defaultBaseUrl = 'https://www.pornhub.org';
  static const String deBaseUrl = 'https://de.pornhub.org';

  static const Map<String, String> requestHeaders = {
    'User-Agent':
        'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36',
    'Cookie':
        'platform=pc; ageVerified=1; age_verified=1; disclaimer=1; IS_MOBILE=0; cookiesBannerSeen=1; hasVisited=1; accessAgeDisclaimerPH=1; RTA=1; accessPH=1;',
    'Referer': 'https://www.pornhub.com/',
    'Accept':
        'text/html,application/xhtml+xml,application/xml;q=0.9,image/avif,image/webp,*/*;q=0.8',
    'Accept-Language': 'en-US,en;q=0.9',
  };

  /// Check whether Pornhub plugin is installed in PluginService
  bool isInstalled() {
    return PluginService.instance.installedPlugins
        .any((p) => (p.id == pluginId || p.id.contains('pornhub')) && p.isInstalled);
  }

  // ── 0. HTTP FETCHING ENGINE (CF PROXY FIRST + DIRECT FALLBACK) ─────────────

  Future<String> _fetchHtml(String targetUrl) async {
    // Normalization
    var clean = targetUrl.trim();
    if (clean.contains('://pornhub.com')) {
      clean = clean.replaceFirst('://pornhub.com', '://www.pornhub.com');
    } else if (clean.contains('://pornhub.org')) {
      clean = clean.replaceFirst('://pornhub.org', '://www.pornhub.org');
    }

    final proxyUrl =
        '${AppConstants.cfWorkerProxyBase}${Uri.encodeComponent(clean)}&referer=${Uri.encodeComponent('https://www.pornhub.com/')}';

    // 1. Try via Edge Worker Proxy (Bypasses ISP DNS/IP blocks in India/Asia)
    try {
      final res = await _client
          .get(Uri.parse(proxyUrl), headers: requestHeaders)
          .timeout(const Duration(seconds: 14));
      if (res.statusCode >= 200 && res.statusCode < 300 && res.body.isNotEmpty) {
        return res.body;
      }
    } catch (_) {}

    // 2. Direct Fallback if proxy failed
    try {
      final res = await _client
          .get(Uri.parse(clean), headers: requestHeaders)
          .timeout(const Duration(seconds: 8));
      if (res.statusCode >= 200 && res.statusCode < 300 && res.body.isNotEmpty) {
        return res.body;
      }
    } catch (_) {}

    return '';
  }

  // ── 1. VIDEO CATALOG & FILTERED LISTING ───────────────────────────────────

  /// Fetches videos list with pagination, category slug, or custom URL
  Future<List<PornhubVideoItem>> fetchVideos({
    int page = 1,
    String? categorySlug,
    String? customUrl,
    String? baseUrl,
  }) async {
    final cacheKey = '$page|${categorySlug ?? ""}|${customUrl ?? ""}|${baseUrl ?? ""}';
    final cached = _catalogCache[cacheKey];
    if (cached != null && !cached.isExpired && cached.data.isNotEmpty) {
      return cached.data;
    }
    String endpointUrl;
    final effectiveBaseUrl = baseUrl ?? defaultBaseUrl;

    if (customUrl != null && customUrl.isNotEmpty) {
      endpointUrl = customUrl.startsWith('http')
          ? customUrl
          : '$effectiveBaseUrl$customUrl';
      if (page > 1 && !endpointUrl.contains('page=')) {
        final separator = endpointUrl.contains('?') ? '&' : '?';
        endpointUrl = '$endpointUrl${separator}page=$page';
      }
    } else if (categorySlug != null && categorySlug.isNotEmpty) {
      final slug = categorySlug.toLowerCase().trim();
      if (slug == 'all' || slug.isEmpty) {
        endpointUrl = page == 1
            ? '$effectiveBaseUrl/video'
            : '$effectiveBaseUrl/video?page=$page';
      } else if (slug == 'trending' || slug == 'hot') {
        endpointUrl = page == 1
            ? '$effectiveBaseUrl/video?o=ht'
            : '$effectiveBaseUrl/video?o=ht&page=$page';
      } else if (slug == 'most-viewed') {
        endpointUrl = page == 1
            ? '$effectiveBaseUrl/video?o=mv'
            : '$effectiveBaseUrl/video?o=mv&page=$page';
      } else if (slug == 'top-rated') {
        endpointUrl = page == 1
            ? '$effectiveBaseUrl/video?o=tr'
            : '$effectiveBaseUrl/video?o=tr&page=$page';
      } else if (slug == 'most-recent' || slug == 'latest') {
        endpointUrl = page == 1
            ? '$effectiveBaseUrl/video?o=mr'
            : '$effectiveBaseUrl/video?o=mr&page=$page';
      } else {
        // Keyword/Category Search
        final encoded = Uri.encodeComponent(categorySlug);
        endpointUrl = page == 1
            ? '$effectiveBaseUrl/video/search?search=$encoded'
            : '$effectiveBaseUrl/video/search?search=$encoded&page=$page';
      }
    } else {
      endpointUrl = page == 1
          ? '$effectiveBaseUrl/video'
          : '$effectiveBaseUrl/video?page=$page';
    }

    try {
      final html = await _fetchHtml(endpointUrl);
      if (html.isNotEmpty) {
        final items = _parseVideoCards(html, baseUrl: effectiveBaseUrl);
        if (items.isNotEmpty) {
          _catalogCache[cacheKey] = _PornhubCacheEntry(items);
        }
        return items;
      }
    } catch (e) {
      debugPrint("PornhubService fetchVideos error: $e");
    }
    return [];
  }

  // ── 2. SEARCH VIDEOS ───────────────────────────────────────────────────────

  /// Searches Pornhub videos by query keyword
  Future<List<PornhubVideoItem>> searchVideos(
    String query, {
    int page = 1,
    String? baseUrl,
  }) async {
    final cleanQuery = query.trim();
    if (cleanQuery.isEmpty) return [];

    final cacheKey = 'search|$cleanQuery|$page|${baseUrl ?? ""}';
    final cached = _catalogCache[cacheKey];
    if (cached != null && !cached.isExpired && cached.data.isNotEmpty) {
      return cached.data;
    }

    final encoded = Uri.encodeComponent(cleanQuery);
    final effectiveBaseUrl = baseUrl ?? defaultBaseUrl;
    final endpointUrl = page == 1
        ? '$effectiveBaseUrl/video/search?search=$encoded'
        : '$effectiveBaseUrl/video/search?search=$encoded&page=$page';

    try {
      final html = await _fetchHtml(endpointUrl);
      if (html.isNotEmpty) {
        final items = _parseVideoCards(html, baseUrl: effectiveBaseUrl);
        if (items.isNotEmpty) {
          _catalogCache[cacheKey] = _PornhubCacheEntry(items);
        }
        return items;
      }
    } catch (e) {
      debugPrint("PornhubService searchVideos error: $e");
    }
    return [];
  }

  // ── 3. HTML PARSING FOR VIDEO CARDS ────────────────────────────────────────

  List<PornhubVideoItem> _parseVideoCards(String html, {String baseUrl = defaultBaseUrl}) {
    final List<PornhubVideoItem> list = [];
    final doc = html_parser.parse(html);

    // Matches video boxes on Pornhub across desktop, mobile and search layouts
    final items = doc.querySelectorAll(
      'li.pcVideoListItem, li.videoBox, .videoblock, ul#videoCategory li, .videoList li',
    );

    for (final it in items) {
      try {
        // 1. Identify link and Viewkey
        final linkEl = it.querySelector('a[href*="view_video.php"]') ??
            it.querySelector('.phimage a') ??
            it.querySelector('.thumbnail a') ??
            it.querySelector('.title a') ??
            it.querySelector('a');

        String href = linkEl?.attributes['href']?.trim() ?? '';
        if (href.isEmpty) continue;

        String id = it.attributes['data-video-vkey']?.trim() ??
            it.attributes['_vkey']?.trim() ??
            it.attributes['data-video-id']?.trim() ??
            '';

        if (id.isEmpty) {
          final vkeyMatch = RegExp(r'viewkey=([a-zA-Z0-9]+)').firstMatch(href);
          if (vkeyMatch != null) {
            id = vkeyMatch.group(1)!;
          }
        }

        if (id.isEmpty && href.contains('/video/')) {
          final vMatch = RegExp(r'/video/([a-zA-Z0-9]+)').firstMatch(href);
          if (vMatch != null) id = vMatch.group(1)!;
        }

        if (id.isEmpty) {
          id = href.hashCode.abs().toString();
        }

        String fullUrl = href.startsWith('http')
            ? href
            : (href.startsWith('/') ? '$baseUrl$href' : '$baseUrl/$href');

        // Normalize URL to pornhub.com (domain-exact, avoids mangling de.pornhub.org)
        final uri = Uri.tryParse(fullUrl);
        final host = uri?.host;
        if (host != null) {
          final normalizedHost = host.replaceFirst('www.', '');
          if (normalizedHost == 'pornhub.org' || normalizedHost == 'pornhubpremium.com') {
            fullUrl = fullUrl.replaceAll(host, 'pornhub.com');
          }
        }

        // 2. Title
        final titleEl = it.querySelector('.title a') ??
            it.querySelector('.vidTitleWrapper a') ??
            it.querySelector('span.title a') ??
            linkEl;

        String title = titleEl?.attributes['title']?.trim() ??
            titleEl?.text.trim() ??
            '';

        if (title.isEmpty) {
          final imgEl = it.querySelector('img');
          title = imgEl?.attributes['alt']?.trim() ??
              imgEl?.attributes['title']?.trim() ??
              'Pornhub Video';
        }

        // Clean redundant title suffixes
        title = title.replaceAll(RegExp(r'\s*[-–|]\s*(?:Pornhub|Free.*)$', caseSensitive: false), '').trim();

        // 3. Thumbnail
        final imgEl = it.querySelector('img');
        String poster = imgEl?.attributes['data-mediumthumb']?.trim() ??
            imgEl?.attributes['data-thumb_url']?.trim() ??
            imgEl?.attributes['data-src']?.trim() ??
            imgEl?.attributes['src']?.trim() ??
            '';

        if (poster.startsWith('//')) {
          poster = 'https:$poster';
        }
        poster = poster.replaceAll('&amp;', '&');

        // Proxy phncdn.com thumbnail to guarantee zero ISP blocks in India/Asia
        if (poster.isNotEmpty &&
            (poster.contains('phncdn.com') || poster.contains('pornhub.com')) &&
            !poster.contains('workers.dev') &&
            !poster.contains('surify.online')) {
          poster =
              '${AppConstants.cfWorkerProxyBase}${Uri.encodeComponent(poster)}&referer=${Uri.encodeComponent('https://www.pornhub.com/')}';
        }

        // 4. Duration
        final durationEl = it.querySelector('.duration') ??
            it.querySelector('var.duration') ??
            it.querySelector('.durationTooltip');
        final duration = durationEl?.text.trim() ?? '';

        // 5. Views
        final viewsEl = it.querySelector('.views var') ??
            it.querySelector('.views') ??
            it.querySelector('.videoViews');
        String views = viewsEl?.text.trim() ?? '';
        if (views.isNotEmpty && !views.toLowerCase().contains('view')) {
          views = '$views views';
        }

        // 6. Rating / Quality
        final ratingEl = it.querySelector('.value') ??
            it.querySelector('.rating') ??
            it.querySelector('.rating-percent');
        final rating = ratingEl?.text.trim() ?? '';

        final qualityEl = it.querySelector('.hd-thumbnail') ?? it.querySelector('.hd');
        final quality = (qualityEl != null || it.innerHtml.contains('class="hd')) ? 'HD' : 'HD';

        // 7. Uploader
        final uploaderEl = it.querySelector('.usernameWrap a') ??
            it.querySelector('.videoUploaderBlock a') ??
            it.querySelector('.usernameWrapper a') ??
            it.querySelector('.videoAddedBy a');
        final uploader = uploaderEl?.text.trim() ?? '';

        // Deduplication
        if (list.any((existing) => existing.id == id || existing.url == fullUrl)) {
          continue;
        }

        list.add(PornhubVideoItem(
          id: id,
          title: title.isNotEmpty ? title : 'Pornhub Video',
          url: fullUrl,
          posterUrl: poster,
          duration: duration,
          quality: quality,
          views: views,
          rating: rating,
          uploader: uploader,
        ));
      } catch (e) {
        debugPrint("Error parsing single Pornhub item: $e");
      }
    }

    return list;
  }

  // ── 4. VIDEO DETAIL & EMBED EXTRACTION ────────────────────────────────────

  /// Fetches comprehensive details, direct stream URLs, and related videos for a Pornhub item
  Future<PornhubVideoDetail?> fetchVideoDetail(PornhubVideoItem video) async {
    final cached = _detailCache[video.url];
    if (cached != null && !cached.isExpired) {
      return cached.data;
    }
    try {
      // 1. Resolve direct stream URLs and qualities via UrlExtractorService
      final extractResult = await UrlExtractorService.extractMediaUrl(video.url);

      String streamUrl = extractResult.extractedMp4Url ?? video.directStreamUrl;
      Map<String, String> qualities = extractResult.qualities ?? {};
      String title = (extractResult.title != null && extractResult.title!.isNotEmpty)
          ? extractResult.title!
          : video.title;
      String poster = (extractResult.thumbnailUrl != null && extractResult.thumbnailUrl!.isNotEmpty)
          ? extractResult.thumbnailUrl!
          : video.posterUrl;
      String duration = extractResult.duration ?? video.duration;

      // 2. Fetch page HTML to get description, tags, and related videos
      String desc = '';
      String uploader = video.uploader;
      String views = video.views;
      String rating = video.rating;
      final List<String> tags = [];
      final List<String> categories = [];
      List<PornhubVideoItem> related = [];

      final html = await _fetchHtml(video.url);
      if (html.isNotEmpty) {
        final doc = html_parser.parse(html);

        // Tags
        final tagLinks = doc.querySelectorAll('a[href*="/video/search?search="], .tagsWrapper a, .video-tags a');
        for (final t in tagLinks) {
          final txt = t.text.trim();
          if (txt.isNotEmpty && !tags.contains(txt) && tags.length < 15) {
            tags.add(txt);
          }
        }

        // Categories
        final catLinks = doc.querySelectorAll('a[href*="/category/"], .categoriesWrapper a');
        for (final c in catLinks) {
          final txt = c.text.trim();
          if (txt.isNotEmpty && !categories.contains(txt) && categories.length < 10) {
            categories.add(txt);
          }
        }

        // Uploader
        if (uploader.isEmpty) {
          final upEl = doc.querySelector('.usernameWrap a, .videoUploaderBlock a, .userInfo a');
          if (upEl != null && upEl.text.trim().isNotEmpty) {
            uploader = upEl.text.trim();
          }
        }

        // Views
        final viewsEl = doc.querySelector('.count, .views .total');
        if (viewsEl != null && viewsEl.text.trim().isNotEmpty) {
          views = viewsEl.text.trim();
        }

        // Rating
        final percentEl = doc.querySelector('.percent, .rating-percent');
        if (percentEl != null && percentEl.text.trim().isNotEmpty) {
          rating = percentEl.text.trim();
        }

        // Description
        final descEl = doc.querySelector('.description, .video-description, #videoInformation');
        if (descEl != null) {
          desc = descEl.text.trim();
        }

        // Related Videos
        related = _parseVideoCards(html);
        related.removeWhere((item) => item.id == video.id || item.url == video.url);
      }

      final updatedVideo = video.copyWith(
        title: title,
        posterUrl: poster,
        duration: duration,
        views: views,
        rating: rating,
        uploader: uploader,
        directStreamUrl: streamUrl,
        qualities: qualities,
        tags: tags,
        categories: categories,
      );

      final detail = PornhubVideoDetail(
        video: updatedVideo,
        streamUrl: streamUrl,
        qualities: qualities,
        description: desc,
        uploader: uploader,
        views: views,
        rating: rating,
        duration: duration,
        tags: tags,
        categories: categories,
        relatedVideos: related,
      );
      _detailCache[video.url] = _PornhubCacheEntry(detail, ttl: const Duration(minutes: 10));
      return detail;
    } catch (e) {
      debugPrint("PornhubService fetchVideoDetail error: $e");
    }
    return null;
  }

  // ── 5. DIRECT PLAYBACK VIA GO SERVER & LIGHTNING RESOLVER ─────────────────

  /// Lightning-fast Pornhub stream resolver — fully parallel race strategy
  Future<String?> resolveStreamFast(PornhubVideoItem video) async {
    try {
      if (video.directStreamUrl.isNotEmpty &&
          (video.directStreamUrl.contains('.mp4') || video.directStreamUrl.contains('.m3u8'))) {
        return video.directStreamUrl;
      }

      final Completer<String?> raceCompleter = Completer<String?>();
      int pending = 2;

      void onCandidate(String? cand) {
        if (!raceCompleter.isCompleted) {
          if (cand != null && cand.isNotEmpty) {
            raceCompleter.complete(cand);
          } else {
            pending--;
            if (pending <= 0) raceCompleter.complete(null);
          }
        }
      }

      // Candidate 1: Direct UrlExtractor (with Edge worker fallback)
      UrlExtractorService.extractMediaUrl(video.url).then((res) {
        onCandidate(res.success && res.extractedMp4Url != null && res.extractedMp4Url!.isNotEmpty
            ? res.extractedMp4Url
            : null);
      }).catchError((_) => onCandidate(null));

      // Candidate 2: Go Backend Extractor
      BackendExtractorService.extract(video.url).then((res) {
        onCandidate(res.success && res.extractedMp4Url != null && res.extractedMp4Url!.isNotEmpty
            ? res.extractedMp4Url
            : null);
      }).catchError((_) => onCandidate(null));

      return await raceCompleter.future.timeout(
        const Duration(seconds: 8),
        onTimeout: () => null,
      );
    } catch (e) {
      debugPrint("PornhubService resolveStreamFast error: $e");
    }
    return null;
  }

  /// Seamlessly extracts stream and plays in the in-app video player (Instant 0ms launch)
  Future<void> playVideo(
    BuildContext context, {
    required PornhubVideoItem video,
    PornhubVideoDetail? detail,
    List<PornhubVideoItem>? playlist,
    int playlistIndex = 0,
  }) async {
    final streamUrl = detail?.streamUrl ?? video.directStreamUrl;
    final authProv = Provider.of<AuthProvider>(context, listen: false);
    final userId = authProv.userModel.uid;

    final linkModel = video.toLinkModel(
      userId,
      streamUrl: streamUrl,
      description: detail?.description,
    );

    // Save to local watch history immediately
    WatchHistoryService.savePosition(
      linkModel.id,
      0,
      link: linkModel,
      isTemp: true,
    );

    // Build player playlist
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

    // Launch player screen immediately with 0ms transition delay
    Navigator.of(context).push(
      VideoPlayerScreen.route(
        link: linkModel,
        playlist: playerPlaylist,
        playlistIndex: playlistIndex,
        isTempPlayback: true,
      ),
    );
  }

  // ── 6. SAVE TO USER SAVED LINKS (CLOUDFLARE D1 DATABASE) ───────────────────

  /// Save video to user's saved library
  Future<bool> saveToSavedLinks(BuildContext context, PornhubVideoItem video, {String? streamUrl}) async {
    final linkProv = Provider.of<LinkProvider>(context, listen: false);
    final authProv = Provider.of<AuthProvider>(context, listen: false);
    final userId = authProv.userModel.uid;

    final link = video.toLinkModel(userId, streamUrl: streamUrl);
    await linkProv.toggleBookmarkLink(userId, link);
    final isNowSaved = linkProv.isLinkSaved(userId, link);

    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            isNowSaved ? "Saved to Bookmarks! 📌" : "Removed from Bookmarks 🔖",
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
          backgroundColor: isNowSaved ? const Color(0xFFFFA31A) : Colors.redAccent,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
    return isNowSaved;
  }

  // ── 7. EXTERNAL URL LAUNCHER ──────────────────────────────────────────────

  /// Open external URL in browser
  Future<void> openExternalUrl(String url) async {
    final uri = Uri.tryParse(url);
    if (uri != null) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }
}
