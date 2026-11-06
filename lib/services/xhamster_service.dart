import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:html/parser.dart' as html_parser;
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../models/xhamster_model.dart';
import '../models/link_model.dart';
import '../providers/auth_provider.dart';
import '../providers/link_provider.dart';
import '../utils/constants.dart';
import '../views/player/video_player_screen.dart';
import 'backend_extractor_service.dart';
import 'plugin_service.dart';
import 'watch_history_service.dart';

/// Central Core Service for xHamster Video Scraping, Stream Resolution & In-App Playback
class _XHamsterCacheEntry<T> {
  final T data;
  final DateTime expiresAt;
  _XHamsterCacheEntry(this.data, {Duration ttl = const Duration(minutes: 6)})
      : expiresAt = DateTime.now().add(ttl);
  bool get isExpired => DateTime.now().isAfter(expiresAt);
}

class XHamsterService {
  static final XHamsterService instance = XHamsterService._internal();
  XHamsterService._internal();

  static final http.Client _client = http.Client();
  static String? _workingMirror;
  static final Map<String, _XHamsterCacheEntry<List<XHamsterVideoItem>>> _catalogCache = {};
  static final Map<String, _XHamsterCacheEntry<XHamsterVideoDetail>> _detailCache = {};

  static const String pluginId = 'com.community.xhamster';
  static const String defaultBaseUrl = 'https://xhwide.com';

  static const List<String> mirrors = [
    'https://xhwide.com',
    'https://xhamster2.desi',
    'https://xhopen.com',
    'https://xhamster.gold',
    'https://xhamster.pet',
    'https://xhvid.com',
    'https://xhamster.desi',
  ];

  static const Map<String, String> requestHeaders = {
    'User-Agent':
        'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36',
    'Cookie': 'platform=pc; ageVerified=1; hasVisited=1',
    'Referer': 'https://xhwide.com/',
    'Accept':
        'text/html,application/xhtml+xml,application/xml;q=0.9,image/avif,image/webp,*/*;q=0.8',
    'Accept-Language': 'en-US,en;q=0.9',
  };

  /// Check whether xHamster plugin is installed in PluginService
  bool isInstalled() {
    return PluginService.instance.installedPlugins
        .any((p) => (p.id == pluginId || p.id.contains('xhamster')) && p.isInstalled);
  }

  // ── 0. HTTP FETCHING ENGINE (MULTI-MIRROR RACE + EDGE PROXY FALLBACK) ──────

  Future<String> _fetchHtml(String pathOrUrl) async {
    String path = pathOrUrl;
    if (path.startsWith('http')) {
      final uri = Uri.tryParse(path);
      if (uri != null) {
        path = uri.path + (uri.hasQuery ? '?${uri.query}' : '');
      }
    }
    if (!path.startsWith('/')) path = '/$path';

    // 1. Fast-Path Working Mirror or Primary Mirror first
    final candidateMirrors = _workingMirror != null
        ? [_workingMirror!, ...mirrors.where((m) => m != _workingMirror)]
        : mirrors;

    for (final mirror in candidateMirrors) {
      final target = '$mirror$path';
      try {
        final res = await _client
            .get(Uri.parse(target), headers: {
              ...requestHeaders,
              'Referer': '$mirror/',
            })
            .timeout(const Duration(seconds: 5));

        if (res.statusCode >= 200 && res.statusCode < 300 && res.body.length > 3000) {
          _workingMirror = mirror;
          return res.body;
        }
      } catch (_) {}
    }

    // Fallback: Edge Worker Proxy with xhwide
    try {
      final target = 'https://xhwide.com$path';
      final proxyUrl =
          '${AppConstants.cfWorkerProxyBase}${Uri.encodeComponent(target)}&referer=${Uri.encodeComponent('https://xhwide.com/')}';
      final res = await http
          .get(Uri.parse(proxyUrl), headers: requestHeaders)
          .timeout(const Duration(seconds: 12));
      if (res.statusCode >= 200 && res.statusCode < 300 && res.body.isNotEmpty) {
        return res.body;
      }
    } catch (_) {}

    return '';
  }

  // ── 1. VIDEO CATALOG & FILTERED LISTING ───────────────────────────────────

  /// Fetches videos list with pagination, category slug, or custom URL
  Future<List<XHamsterVideoItem>> fetchVideos({
    int page = 1,
    String? categorySlug,
    String? customUrl,
  }) async {
    final cacheKey = 'videos|$page|${categorySlug ?? ''}|${customUrl ?? ''}';
    final cached = _catalogCache[cacheKey];
    if (cached != null && !cached.isExpired && cached.data.isNotEmpty) {
      return cached.data;
    }
    String path;

    if (customUrl != null && customUrl.isNotEmpty) {
      path = customUrl;
    } else if (categorySlug != null && categorySlug.isNotEmpty) {
      final slug = categorySlug.toLowerCase().trim();
      if (slug == 'all' || slug.isEmpty) {
        path = page == 1 ? '/best' : '/best/$page';
      } else if (slug == 'best') {
        path = page == 1 ? '/best' : '/best/$page';
      } else if (slug == 'trending') {
        path = page == 1 ? '/search/trending' : '/search/trending/$page';
      } else {
        path = page == 1
            ? '/search/${Uri.encodeComponent(slug)}'
            : '/search/${Uri.encodeComponent(slug)}/$page';
      }
    } else {
      path = page == 1 ? '/best' : '/best/$page';
    }

    try {
      final html = await _fetchHtml(path);
      if (html.isNotEmpty) {
        final items = _parseVideoCards(html);
        if (items.isNotEmpty) {
          _catalogCache[cacheKey] = _XHamsterCacheEntry(items);
        }
        return items;
      }
    } catch (e) {
      debugPrint("XHamsterService fetchVideos error: $e");
    }
    return [];
  }

  // ── 2. SEARCH VIDEOS ───────────────────────────────────────────────────────

  /// Searches xHamster videos by query keyword
  Future<List<XHamsterVideoItem>> searchVideos(
    String query, {
    int page = 1,
  }) async {
    final cleanQuery = query.trim();
    if (cleanQuery.isEmpty) return [];

    final cacheKey = 'search|$page|$cleanQuery';
    final cached = _catalogCache[cacheKey];
    if (cached != null && !cached.isExpired && cached.data.isNotEmpty) {
      return cached.data;
    }

    final encoded = Uri.encodeComponent(cleanQuery);
    final path = page == 1 ? '/search/$encoded' : '/search/$encoded/$page';

    try {
      final html = await _fetchHtml(path);
      if (html.isNotEmpty) {
        final items = _parseVideoCards(html);
        if (items.isNotEmpty) {
          _catalogCache[cacheKey] = _XHamsterCacheEntry(items);
        }
        return items;
      }
    } catch (e) {
      debugPrint("XHamsterService searchVideos error: $e");
    }
    return [];
  }

  // ── 3. HTML PARSING FOR VIDEO CARDS ────────────────────────────────────────

  List<XHamsterVideoItem> _parseVideoCards(String html) {
    final List<XHamsterVideoItem> list = [];
    final doc = html_parser.parse(html);

    final items = doc.querySelectorAll(
      'div.video-thumb, div[data-video-id], div.thumb-list__item, .video-thumb--type-video',
    );

    for (final it in items) {
      try {
        // 1. Link & ID
        final linkEl = it.querySelector('a[data-role="thumb-link"]') ??
            it.querySelector('a[href*="/videos/"]') ??
            it.querySelector('a.video-thumb-info__name') ??
            it.querySelector('a');

        String href = linkEl?.attributes['href']?.trim() ?? '';
        if (href.isEmpty) continue;

        String id = it.attributes['data-video-id']?.trim() ?? '';
        if (id.isEmpty) {
          final idMatch = RegExp(r'-xh([a-zA-Z0-9]+)').firstMatch(href);
          if (idMatch != null) {
            id = idMatch.group(1)!;
          }
        }
        if (id.isEmpty) {
          final numMatch = RegExp(r'/videos/[^/]+-(\d+)').firstMatch(href);
          if (numMatch != null) id = numMatch.group(1)!;
        }
        if (id.isEmpty) {
          id = href.hashCode.abs().toString();
        }

        String fullUrl = href.startsWith('http')
            ? href
            : (href.startsWith('/') ? '$defaultBaseUrl$href' : '$defaultBaseUrl/$href');

        // Normalize URL to xhamster.com for canonical sharing
        fullUrl = fullUrl.replaceAll('xhwide.com', 'xhamster.com')
            .replaceAll('xhopen.com', 'xhamster.com')
            .replaceAll('xhamster2.desi', 'xhamster.com');

        // 2. Title
        final titleEl = it.querySelector('a.video-thumb-info__name') ??
            it.querySelector('.titleContainer a') ??
            linkEl;

        String title = titleEl?.attributes['title']?.trim() ??
            titleEl?.attributes['aria-label']?.trim() ??
            titleEl?.text.trim() ??
            '';

        if (title.isEmpty) {
          final imgEl = it.querySelector('img');
          title = imgEl?.attributes['alt']?.trim() ??
              imgEl?.attributes['aria-label']?.trim() ??
              'xHamster Video';
        }

        title = title.replaceAll(RegExp(r'\s*[-–|]\s*(?:xHamster|Free.*)$', caseSensitive: false), '').trim();

        // 3. Thumbnail
        final imgEl = it.querySelector('img');
        String poster = imgEl?.attributes['src']?.trim() ??
            imgEl?.attributes['data-src']?.trim() ??
            '';

        if (poster.isEmpty && imgEl?.attributes['srcset'] != null) {
          final parts = imgEl!.attributes['srcset']!.split(',');
          if (parts.isNotEmpty) {
            poster = parts.last.trim().split(' ').first;
          }
        }

        if (poster.isEmpty) {
          final noScriptImg = it.querySelector('noscript img');
          poster = noScriptImg?.attributes['src']?.trim() ?? '';
        }

        if (poster.startsWith('//')) {
          poster = 'https:$poster';
        }
        poster = poster.replaceAll('&amp;', '&');

        // 4. Duration
        final durationEl = it.querySelector('[data-role="video-duration"]') ??
            it.querySelector('.thumb-image-container__duration') ??
            it.querySelector('.duration');
        final duration = durationEl?.text.trim() ?? '';

        // 5. Views
        final viewsEl = it.querySelector('.video-thumb-views') ??
            it.querySelector('.views');
        final views = viewsEl?.text.trim() ?? '';

        // 6. Quality (4K or HD)
        final is4K = it.innerHtml.contains('format-4k') || it.innerHtml.contains('4K');
        final quality = is4K ? '4K UHD' : 'HD';

        // 7. Uploader
        final uploaderEl = it.querySelector('a.video-uploader__name') ??
            it.querySelector('.video-uploader-data a');
        final uploader = uploaderEl?.text.trim() ?? '';

        // Deduplication
        if (list.any((existing) => existing.id == id || existing.url == fullUrl)) {
          continue;
        }

        list.add(XHamsterVideoItem(
          id: id,
          title: title.isNotEmpty ? title : 'xHamster Video',
          url: fullUrl,
          posterUrl: poster,
          duration: duration,
          quality: quality,
          views: views,
          uploader: uploader,
        ));
      } catch (e) {
        debugPrint("Error parsing single xHamster item: $e");
      }
    }

    return list;
  }

  // ── 4. VIDEO DETAIL & STREAM RESOLUTION ───────────────────────────────────

  /// Fetches comprehensive details, direct playable stream URLs, and related videos
  Future<XHamsterVideoDetail?> fetchVideoDetail(XHamsterVideoItem video) async {
    try {
      // 1. Fetch direct video page from mirror
      String pageUrl = video.url;
      final uri = Uri.tryParse(pageUrl);
      final path = (uri != null) ? uri.path : pageUrl;

      final html = await _fetchHtml(path);
      if (html.isEmpty) {
        // Fallback to backend extractor
        final backendRes = await BackendExtractorService.extract(video.url);
        if (backendRes.success) {
          String fbStream = backendRes.extractedMp4Url ?? '';
          if (fbStream.contains('_TPL_.')) {
            fbStream = backendRes.qualities?['720p'] ??
                backendRes.qualities?['480p'] ??
                backendRes.qualities?['1080p'] ??
                fbStream.replaceFirst('_TPL_.', '720p.');
          }
      final detail = XHamsterVideoDetail(
            video: video.copyWith(
              directStreamUrl: fbStream,
              posterUrl: backendRes.thumbnailUrl ?? video.posterUrl,
              title: backendRes.title ?? video.title,
              duration: backendRes.duration ?? video.duration,
              qualities: backendRes.qualities,
            ),
            streamUrl: fbStream,
            qualities: backendRes.qualities ?? {},
            uploader: video.uploader,
            views: video.views,
            duration: backendRes.duration ?? video.duration,
      );
      _detailCache[video.url] = _XHamsterCacheEntry(detail, ttl: const Duration(minutes: 10));
      return detail;
        }
        return null;
      }

      final doc = html_parser.parse(html);

      // Title & Thumbnail
      String title = video.title;
      final ogTitle = doc.querySelector('meta[property="og:title"]')?.attributes['content'];
      if (ogTitle != null && ogTitle.isNotEmpty) {
        title = ogTitle.replaceAll(RegExp(r'\s*[-–|]\s*(?:xHamster|Free.*)$', caseSensitive: false), '').trim();
      }

      String poster = video.posterUrl;
      final ogImg = doc.querySelector('meta[property="og:image"]')?.attributes['content'];
      if (ogImg != null && ogImg.isNotEmpty) {
        poster = ogImg.trim().replaceAll('&amp;', '&');
      }

      // Stream Extraction from HTML
      String streamUrl = '';
      final Map<String, String> qualities = {};

      // A. Extract master m3u8
      final m3u8Match = RegExp(r'https?://[^\s"<>]+?\.m3u8[^\s"<>]*').firstMatch(html);
      if (m3u8Match != null) {
        streamUrl = m3u8Match.group(0)!.replaceAll(r'\/', '/');
      }

      // B. Parse window.initials for video data
      final initialsMatch = RegExp(r'window\.initials\s*=\s*(\{.*?\});').firstMatch(html);
      String duration = video.duration;
      String desc = '';
      String uploader = video.uploader;
      String views = video.views;
      final List<String> tags = [];
      final List<String> categories = [];

      if (initialsMatch != null) {
        try {
          final Map<String, dynamic> initData = jsonDecode(initialsMatch.group(1)!);
          final vm = initData['videoModel'] as Map<String, dynamic>?;
          if (vm != null) {
            if (vm['title'] != null && vm['title'].toString().isNotEmpty) {
              title = vm['title'].toString();
            }
            if (vm['duration'] != null) {
              final durInt = int.tryParse(vm['duration'].toString()) ?? 0;
              if (durInt > 0) {
                final m = durInt ~/ 60;
                final s = durInt % 60;
                duration = '$m:${s.toString().padLeft(2, '0')}';
              }
            }
            if (vm['thumbUrl'] != null && poster.isEmpty) {
              poster = vm['thumbUrl'].toString();
            }
            if (vm['views'] != null) {
              views = '${vm['views']} views';
            }
            if (vm['description'] != null) {
              desc = vm['description'].toString();
            }
          }
        } catch (_) {}
      }

      // C. Fallback direct MP4 from HTML
      if (streamUrl.isEmpty) {
        final mp4Match = RegExp(r'https?://[^\s"<>]+?\.(?:xhcdn|xhpingcdn)\.com/[^\s"<>]+?\.mp4[^\s"<>]*').firstMatch(html);
        if (mp4Match != null) {
          streamUrl = mp4Match.group(0)!.replaceAll(r'\/', '/');
        }
      }

      // Hardware decoder compatibility: convert AV1 to H.264
      if (streamUrl.contains('.av1.')) {
        streamUrl = streamUrl.replaceAll('.av1.', '.h264.');
      }

      // Multi-resolution m3u8 quality expansion
      if (streamUrl.contains('multi=')) {
        for (final q in ['2160p', '1080p', '720p', '480p', '240p']) {
          if (streamUrl.contains(q)) {
            String qUrl = streamUrl;
            if (streamUrl.contains('_TPL_.')) {
              qUrl = streamUrl.replaceFirst('_TPL_.', '$q.');
            }
            if (qUrl.contains('.av1.')) {
              qUrl = qUrl.replaceAll('.av1.', '.h264.');
            }
            if (!qUrl.contains('surify.online') && !qUrl.contains('workers.dev')) {
              qUrl = '${AppConstants.cfWorkerProxyBase}${Uri.encodeComponent(qUrl)}&referer=${Uri.encodeComponent("https://xhwide.com/")}';
            }
            qualities[q == '2160p' ? '4K UHD' : q] = qUrl;
          }
        }
      }

      if (streamUrl.contains('_TPL_.')) {
        streamUrl = qualities['720p'] ??
            qualities['480p'] ??
            qualities['1080p'] ??
            qualities['4K UHD'] ??
            (qualities.isNotEmpty ? qualities.values.first : streamUrl.replaceFirst('_TPL_.', '720p.'));
      }
      if (streamUrl.isNotEmpty && !streamUrl.contains('surify.online') && !streamUrl.contains('workers.dev')) {
        streamUrl = '${AppConstants.cfWorkerProxyBase}${Uri.encodeComponent(streamUrl)}&referer=${Uri.encodeComponent("https://xhwide.com/")}';
      }

      // Related Videos
      final related = _parseVideoCards(html);
      related.removeWhere((item) => item.id == video.id || item.url == video.url);

      // Tags
      final tagLinks = doc.querySelectorAll('a[href*="/search/"], .video-tags a, a.tag');
      for (final t in tagLinks) {
        final txt = t.text.trim();
        if (txt.isNotEmpty && !tags.contains(txt) && tags.length < 15) {
          tags.add(txt);
        }
      }

      final updatedVideo = video.copyWith(
        title: title,
        posterUrl: poster,
        duration: duration,
        views: views,
        uploader: uploader,
        directStreamUrl: streamUrl,
        qualities: qualities,
        tags: tags,
        categories: categories,
      );

      final detail = XHamsterVideoDetail(
        video: updatedVideo,
        streamUrl: streamUrl,
        qualities: qualities,
        description: desc,
        uploader: uploader,
        views: views,
        duration: duration,
        tags: tags,
        categories: categories,
        relatedVideos: related,
      );
      _detailCache[video.url] = _XHamsterCacheEntry(detail, ttl: const Duration(minutes: 10));
      return detail;
    } catch (e) {
      debugPrint("XHamsterService fetchVideoDetail error: $e");
    }
    return null;
  }

  // ── 5. DIRECT PLAYBACK & FAST RESOLVER ─────────────────────────────────────

  /// Lightning-fast xHamster stream resolver
  Future<String?> resolveStreamFast(XHamsterVideoItem video) async {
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

      // Candidate 1: Client Direct Mirror Extractor
      fetchVideoDetail(video).then((detail) {
        onCandidate(detail?.streamUrl.isNotEmpty == true ? detail!.streamUrl : null);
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
      debugPrint("XHamsterService resolveStreamFast error: $e");
    }
    return null;
  }

  /// Plays video seamlessly in the in-app player with 0ms delay
  Future<void> playVideo(
    BuildContext context, {
    required XHamsterVideoItem video,
    XHamsterVideoDetail? detail,
    List<XHamsterVideoItem>? playlist,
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
  Future<bool> saveToSavedLinks(BuildContext context, XHamsterVideoItem video, {String? streamUrl}) async {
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
          backgroundColor: isNowSaved ? const Color(0xFFFF2D55) : Colors.redAccent,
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
