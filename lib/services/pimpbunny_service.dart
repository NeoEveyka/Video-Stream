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

  /// Check whether PimpBunny plugin is installed in PluginService
  bool isInstalled() {
    return PluginService.instance.installedPlugins
        .any((p) => (p.id == pluginId || p.id.contains('pimpbunny')) && p.isInstalled);
  }

  // ── 0. HTTP FETCHING ENGINE (DIRECT FIRST + EDGE PROXY FALLBACK) ───────────

  Future<String> _fetchHtml(String targetUrl) async {
    var clean = targetUrl.trim();
    if (!clean.startsWith('http')) {
      if (!clean.startsWith('/')) clean = '/$clean';
      clean = '$defaultBaseUrl$clean';
    }

    // 1. Direct fetch (PimpBunny works directly without blocking)
    try {
      final res = await _client
          .get(Uri.parse(clean), headers: requestHeaders)
          .timeout(const Duration(seconds: 15));
      if (res.statusCode >= 200 && res.statusCode < 300 && res.body.isNotEmpty) {
        return res.body;
      }
    } catch (_) {}

    // 2. Fallback: Edge Worker Proxy (Bypasses local ISP blocks if any)
    try {
      final proxyUrl =
          '${AppConstants.cfWorkerProxyBase}${Uri.encodeComponent(clean)}&referer=${Uri.encodeComponent('https://pimpbunny.com/')}';
      final res = await _client
          .get(Uri.parse(proxyUrl), headers: requestHeaders)
          .timeout(const Duration(seconds: 12));
      if (res.statusCode >= 200 && res.statusCode < 300 && res.body.isNotEmpty) {
        return res.body;
      }
    } catch (_) {}

    return '';
  }

  // ── 1. VIDEO CATALOG & FILTERED LISTING ───────────────────────────────────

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

  // ── 2. SEARCH ENGINE ──────────────────────────────────────────────────────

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

  // ── 3. CARD PARSER ────────────────────────────────────────────────────────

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
          if (!href.contains('/videos/')) continue;

          final fullUrl = href.startsWith('http') ? href : '$defaultBaseUrl$href';
          final slugMatch = RegExp(r'/videos/([^/]+)').firstMatch(fullUrl);
          final id = slugMatch?.group(1) ?? '';
          if (id.isEmpty || seenIds.contains(id)) continue;

          final imgEl = el.querySelector('img');
          final poster = imgEl?.attributes['data-original'] ??
              imgEl?.attributes['data-webp'] ??
              imgEl?.attributes['src'] ??
              '';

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
    // 1. Link & ID
    final hrefMatch = RegExp(r'href="(https://pimpbunny\.com/videos/[^"/]+/?|/videos/[^"/]+/?)"').firstMatch(chunk);
    if (hrefMatch == null) return null;
    var rawHref = hrefMatch.group(1)!;
    final fullUrl = rawHref.startsWith('http') ? rawHref : '$defaultBaseUrl$rawHref';

    final idMatch = RegExp(r'/videos/([^/]+)').firstMatch(fullUrl);
    final id = idMatch?.group(1) ?? '';
    if (id.isEmpty) return null;

    // 2. Poster & Preview
    final posterMatch = RegExp(r'(?:data-original|data-webp)="([^"]+)"').firstMatch(chunk) ??
        RegExp(r'<img[^>]+src="(https://[^"]+)"').firstMatch(chunk);
    final posterUrl = posterMatch?.group(1) ?? '';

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

  // ── 4. VIDEO DETAIL & DIRECT STREAM EXTRACTION ─────────────────────────────

  /// Fetches video details, multi-resolution direct MP4 streams, and related clips
  Future<PimpbunnyVideoDetail?> fetchVideoDetail(PimpbunnyVideoItem video) async {
    final cached = _detailCache[video.url];
    if (cached != null && !cached.isExpired) {
      return cached.data;
    }

    try {
      final html = await _fetchHtml(video.url);
      if (html.isEmpty) return null;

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

      // Pick best stream URL (1080p -> 720p -> 480p -> 360p -> first)
      String primaryStream = '';
      if (qualities.containsKey('1080p')) {
        primaryStream = qualities['1080p']!;
      } else if (qualities.containsKey('720p')) {
        primaryStream = qualities['720p']!;
      } else if (qualities.containsKey('480p')) {
        primaryStream = qualities['480p']!;
      } else if (qualities.isNotEmpty) {
        primaryStream = qualities.values.first;
      }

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
          directStreamUrl: primaryStream,
          qualities: qualities,
          categories: categories.isNotEmpty ? categories : video.categories,
          tags: tags.isNotEmpty ? tags : video.tags,
        ),
        streamUrl: primaryStream,
        qualities: qualities,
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
    return null;
  }

  bool _isValidStreamUrl(String url) {
    if (url.isEmpty) return false;
    if (url.contains('upgrade=true') || url.contains('/upgrade/')) return false;
    return url.contains('.mp4') || url.contains('.m3u8') || url.contains('/get_file/');
  }

  // ── 5. IN-APP PLAYBACK & LINK SAVING ───────────────────────────────────────

  /// Seamless one-click player launcher
  Future<void> playVideo(
    BuildContext context, {
    required PimpbunnyVideoItem video,
    String? chosenQuality,
    List<PimpbunnyVideoItem>? playlist,
  }) async {
    // 1. Resolve direct stream if needed
    String effectiveStream = video.directStreamUrl;
    Map<String, String> qualities = video.qualities ?? {};

    if (effectiveStream.isEmpty || qualities.isEmpty) {
      final detail = await fetchVideoDetail(video);
      if (detail != null && detail.hasDirectStream) {
        effectiveStream = detail.streamUrl;
        qualities = detail.qualities;
      }
    }

    if (chosenQuality != null && qualities.containsKey(chosenQuality)) {
      effectiveStream = qualities[chosenQuality]!;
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

    // 3. Record in Watch History
    WatchHistoryService.savePosition(link.id, 0, link: link, isTemp: true);

    // 4. Build playlist of LinkModels if available
    final List<LinkModel>? playlistLinks = playlist
        ?.map((p) => p.toLinkModel(userId))
        .toList();

    // 5. Navigate to VideoPlayerScreen
    if (context.mounted) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => VideoPlayerScreen(
            link: link,
            playlist: playlistLinks,
          ),
        ),
      );
    }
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
