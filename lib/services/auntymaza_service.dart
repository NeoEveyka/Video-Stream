import 'dart:async';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:html/parser.dart' as html_parser;
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../models/auntymaza_model.dart';
import '../models/link_model.dart';
import '../providers/auth_provider.dart';
import '../providers/link_provider.dart';
import '../utils/constants.dart';
import '../views/player/video_player_screen.dart';
import 'plugin_service.dart';
import 'watch_history_service.dart';

/// Central Core Service for AuntyMaza Video Scraping, Direct Go-Engine Stream Extraction & Playback
class AuntyMazaService {
  static final AuntyMazaService instance = AuntyMazaService._internal();
  AuntyMazaService._internal();

  static const String pluginId = 'com.community.auntymaza';
  static const String defaultBaseUrl = 'https://auntymaza.co.im';

  static const Map<String, String> requestHeaders = {
    'User-Agent':
        'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36',
    'Referer': 'https://auntymaza.co.im/',
    'Accept':
        'text/html,application/xhtml+xml,application/xml;q=0.9,image/avif,image/webp,*/*;q=0.8',
    'Accept-Language': 'en-US,en;q=0.9',
  };

  /// Check whether AuntyMaza plugin is installed in PluginService
  bool isInstalled() {
    return PluginService.instance.installedPlugins.any(
        (p) => (p.id == pluginId || p.id.contains('auntymaza')) && p.isInstalled);
  }

  // ── 1. VIDEO CATALOG & FILTERED LISTING ───────────────────────────────────

  /// Fetches videos list with pagination, category or tag
  Future<List<AuntyMazaVideoItem>> fetchVideos({
    int page = 1,
    String? categorySlug,
    String? tagSlug,
    String? customUrl,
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
      final cleanTag =
          tagSlug.replaceAll('/tag/', '').replaceAll('/', '').trim();
      endpointUrl = page == 1
          ? '$defaultBaseUrl/tag/$cleanTag/'
          : '$defaultBaseUrl/tag/$cleanTag/page/$page/';
    } else if (categorySlug != null && categorySlug.isNotEmpty) {
      final cleanSlug =
          categorySlug.replaceAll('/category/', '').replaceAll('/', '').trim();
      if (cleanSlug.isEmpty || cleanSlug == 'all') {
        endpointUrl =
            page == 1 ? '$defaultBaseUrl/' : '$defaultBaseUrl/page/$page/';
      } else {
        endpointUrl = page == 1
            ? '$defaultBaseUrl/category/$cleanSlug/'
            : '$defaultBaseUrl/category/$cleanSlug/page/$page/';
      }
    } else {
      endpointUrl =
          page == 1 ? '$defaultBaseUrl/' : '$defaultBaseUrl/page/$page/';
    }

    try {
      final res = await http
          .get(Uri.parse(endpointUrl), headers: requestHeaders)
          .timeout(const Duration(seconds: 12));

      if (res.statusCode >= 200 && res.statusCode < 300) {
        return _parseArticlesFromHtml(res.body);
      }
    } catch (e) {
      debugPrint("AuntyMazaService fetchVideos error: $e");
    }
    return [];
  }

  // ── 2. SEARCH VIDEOS ──────────────────────────────────────────────────────

  /// Search AuntyMaza videos by search term
  Future<List<AuntyMazaVideoItem>> searchVideos(String query, {int page = 1}) async {
    final cleanQuery = Uri.encodeComponent(query.trim());
    final searchUrl = page == 1
        ? '$defaultBaseUrl/?s=$cleanQuery'
        : '$defaultBaseUrl/page/$page/?s=$cleanQuery';

    try {
      final res = await http
          .get(Uri.parse(searchUrl), headers: requestHeaders)
          .timeout(const Duration(seconds: 12));

      if (res.statusCode >= 200 && res.statusCode < 300) {
        return _parseArticlesFromHtml(res.body);
      }
    } catch (e) {
      debugPrint("AuntyMazaService searchVideos error: $e");
    }
    return [];
  }

  // ── 3. PARSING VIDEO ARTICLES ─────────────────────────────────────────────

  List<AuntyMazaVideoItem> _parseArticlesFromHtml(String html) {
    final List<AuntyMazaVideoItem> list = [];
    final doc = html_parser.parse(html);
    final articles = doc.querySelectorAll('article');

    for (final article in articles) {
      try {
        final aTag = article.querySelector('a');
        if (aTag == null) continue;

        final videoUrl = aTag.attributes['href']?.trim() ?? '';
        if (videoUrl.isEmpty || !videoUrl.startsWith('http')) continue;

        // Skip non-video links
        if (videoUrl.contains('/category/') ||
            videoUrl.contains('/tag/') ||
            videoUrl.contains('/actor/') ||
            videoUrl.contains('/page/')) {
          continue;
        }

        // Title
        String title = aTag.attributes['title']?.trim() ?? '';
        if (title.isEmpty) {
          final hElement = article.querySelector('h2, h3, .entry-title, .video-title');
          title = hElement?.text.trim() ?? '';
        }
        if (title.isEmpty) {
          final img = article.querySelector('img');
          title = img?.attributes['alt']?.trim() ?? '';
        }
        title = title.replaceAll(RegExp(r'\s*[-|–]\s*(?:Aunty\s*Maza|Watch Free.*)$'), '').trim();
        if (title.isEmpty) title = 'AuntyMaza Video';

        // Thumbnail
        final img = article.querySelector('img');
        String thumb = img?.attributes['src']?.trim() ?? '';
        if (thumb.isEmpty || thumb.contains('data:image')) {
          thumb = img?.attributes['data-src']?.trim() ??
              img?.attributes['data-lazy-src']?.trim() ??
              img?.attributes['srcset']?.split(' ').first.trim() ??
              '';
        }

        // Duration
        final durElem = article.querySelector('.duration');
        final duration = durElem?.text.trim() ?? '';

        // Views
        final viewsElem = article.querySelector('.views');
        final views = viewsElem?.text.trim() ?? '';

        // Rating
        final rateElem = article.querySelector('.rate');
        final rating = rateElem?.text.trim() ?? '';

        // Quality
        final isHd = article.querySelector('.hd-video') != null ||
            article.text.contains('HD');
        final quality = isHd ? 'HD' : 'SD';

        // ID from URL slug
        final uri = Uri.tryParse(videoUrl);
        String id = '';
        if (uri != null && uri.pathSegments.isNotEmpty) {
          id = uri.pathSegments.where((s) => s.isNotEmpty).last;
        }
        if (id.isEmpty) {
          id = videoUrl.hashCode.toString();
        }

        list.add(AuntyMazaVideoItem(
          id: id,
          title: title,
          url: videoUrl,
          posterUrl: thumb,
          duration: duration,
          quality: quality,
          views: views,
          rating: rating,
        ));
      } catch (e) {
        debugPrint("Error parsing single AuntyMaza article: $e");
      }
    }

    return list;
  }

  // ── 4. VIDEO DETAIL & EMBED EXTRACTION ────────────────────────────────────

  /// Fetches comprehensive details for an AuntyMaza video post
  Future<AuntyMazaVideoDetail?> fetchVideoDetail(AuntyMazaVideoItem video) async {
    try {
      final res = await http
          .get(Uri.parse(video.url), headers: requestHeaders)
          .timeout(const Duration(seconds: 12));

      if (res.statusCode < 200 || res.statusCode >= 300) {
        return null;
      }

      final doc = html_parser.parse(res.body);

      // 1. Title
      final titleElem = doc.querySelector('h1.entry-title') ?? doc.querySelector('h1');
      String title = titleElem?.text.trim() ?? video.title;
      title = title.replaceAll(RegExp(r'\s*[-|–]\s*(?:Aunty\s*Maza|Watch Free.*)$'), '').trim();

      // 2. Poster / Thumbnail
      String poster = video.posterUrl;
      final ogImg = doc.querySelector('meta[property="og:image"]');
      if (ogImg != null && (ogImg.attributes['content'] ?? '').isNotEmpty) {
        poster = ogImg.attributes['content']!.trim();
      }

      // 3. Description
      final descElem = doc.querySelector('.entry-content, .video-details, .post-entry');
      final desc = descElem?.text.trim() ?? '';

      // 4. Tags & Categories
      final List<String> tags = [];
      final tagLinks = doc.querySelectorAll('a[href*="/tag/"]');
      for (final t in tagLinks) {
        final tText = t.text.trim();
        if (tText.isNotEmpty && !tags.contains(tText)) {
          tags.add(tText);
        }
      }

      final List<String> categories = [];
      final catLinks = doc.querySelectorAll('a[href*="/category/"]');
      for (final c in catLinks) {
        final cText = c.text.trim();
        if (cText.isNotEmpty && !categories.contains(cText)) {
          categories.add(cText);
        }
      }

      // 5. Embed iframe
      String embedUrl = '';
      final iframes = doc.querySelectorAll('iframe');
      for (final ifr in iframes) {
        final src = ifr.attributes['src']?.trim() ?? '';
        if (src.isNotEmpty && (src.contains('lulu') || src.contains('embed') || src.contains('video'))) {
          embedUrl = src;
          break;
        }
      }

      // 6. Direct video or stream URLs
      String streamUrl = '';
      final videoTags = doc.querySelectorAll('video, source');
      for (final vt in videoTags) {
        final src = vt.attributes['src']?.trim() ?? '';
        if (src.contains('.mp4') || src.contains('.m3u8')) {
          streamUrl = src;
          break;
        }
      }

      // 7. Download links
      final List<String> downloadLinks = [];
      final allLinks = doc.querySelectorAll('a');
      for (final a in allLinks) {
        final href = a.attributes['href']?.trim() ?? '';
        if (href.isNotEmpty && (href.contains('shavetape') || href.contains('tpead') || href.contains('cloudfam') || href.contains('frdl'))) {
          downloadLinks.add(href);
        }
      }

      // 8. Related videos
      final related = _parseArticlesFromHtml(res.body);
      related.removeWhere((item) => item.id == video.id || item.url == video.url);

      final updatedVideo = video.copyWith(
        title: title.isNotEmpty ? title : video.title,
        posterUrl: poster.isNotEmpty ? poster : video.posterUrl,
        categories: categories,
        tags: tags,
      );

      return AuntyMazaVideoDetail(
        video: updatedVideo,
        streamUrl: streamUrl,
        embedUrl: embedUrl,
        description: desc,
        tags: tags,
        categories: categories,
        relatedVideos: related,
        downloadLinks: downloadLinks,
      );
    } catch (e) {
      debugPrint("AuntyMazaService fetchVideoDetail error: $e");
    }
    return null;
  }

  // ── 5. DIRECT PLAYBACK VIA GO SERVER & LIGHTNING RESOLVER ─────────────────

  static final RegExp _wordCharRe = RegExp(r'\b\w+\b');
  static final RegExp _deanTailRe = RegExp(r''',\s*(\d+)\s*,\s*(\d+)\s*,\s*['"](.*?)['"]\.split\(['"]\|['"]\)''');

  static String _toBaseN(int num, int base) {
    const digits = "0123456789abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ";
    if (num == 0 || base <= 0 || base > digits.length) return "0";
    final result = <String>[];
    int n = num;
    while (n > 0) {
      result.add(digits[n % base]);
      n ~/= base;
    }
    return result.reversed.join();
  }

  /// Unpacks standard Dean Edwards packed javascript for instant client-side decoding
  static String unpackDeanEdwards(String script) {
    int callIdx = script.indexOf('eval(function(p,a,c,k,e,d)');
    if (callIdx < 0) {
      callIdx = script.indexOf('function(p,a,c,k,e,d)');
    }
    if (callIdx < 0) return script;

    final sub = script.substring(callIdx);
    final openIdx = sub.indexOf('}(');
    if (openIdx < 0) return script;

    final argStart = callIdx + openIdx + 2;
    final afterArgs = script.substring(argStart);

    final tailMatch = _deanTailRe.firstMatch(afterArgs);
    if (tailMatch == null || tailMatch.groupCount < 3) return script;

    final tailStart = tailMatch.start;
    String p = afterArgs.substring(0, tailStart).trim();
    if (p.startsWith("'") && p.endsWith("'") && p.length >= 2) {
      p = p.substring(1, p.length - 1);
    } else if (p.startsWith('"') && p.endsWith('"') && p.length >= 2) {
      p = p.substring(1, p.length - 1);
    }

    final a = int.tryParse(tailMatch.group(1) ?? '') ?? 0;
    final c = int.tryParse(tailMatch.group(2) ?? '') ?? 0;
    if (a <= 0 || c <= 0) return script;
    final k = (tailMatch.group(3) ?? '').split('|');

    final lookup = <String, String>{};
    for (int idx = c - 1; idx >= 0; idx--) {
      final token = _toBaseN(idx, a);
      if (idx < k.length && k[idx].isNotEmpty) {
        lookup[token] = k[idx];
      }
    }

    return p.replaceAllMapped(_wordCharRe, (match) {
      final word = match.group(0) ?? '';
      return lookup[word] ?? word;
    });
  }

  /// Lightning-fast AuntyMaza stream resolver — fully parallel race strategy (~1.5-2.5s)
  Future<String?> resolveStreamFast(AuntyMazaVideoItem video) async {
    try {
      final pageHeaders = {
        'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36',
        'Referer': 'https://auntymaza.co.im/',
      };
      final pageProxy = '${AppConstants.cfWorkerProxyBase}${Uri.encodeComponent(video.url)}&referer=${Uri.encodeComponent('https://auntymaza.co.im/')}';

      // ── Step 1: Race direct page fetch vs CF proxy in parallel ──
      final Completer<String> pageCompleter = Completer<String>();
      int pagePending = 2;
      void onPage(String body) {
        if (!pageCompleter.isCompleted) {
          if (body.isNotEmpty && body.length > 300) {
            pageCompleter.complete(body);
          } else {
            pagePending--;
            if (pagePending <= 0) pageCompleter.complete('');
          }
        }
      }
      http.get(Uri.parse(video.url), headers: pageHeaders)
          .timeout(const Duration(milliseconds: 1800))
          .then((r) => onPage(r.statusCode == 200 ? r.body : ''))
          .catchError((_) => onPage(''));
      http.get(Uri.parse(pageProxy), headers: pageHeaders)
          .timeout(const Duration(milliseconds: 2500))
          .then((r) => onPage(r.statusCode == 200 ? r.body : ''))
          .catchError((_) => onPage(''));

      final pageBody = await pageCompleter.future.timeout(
        const Duration(seconds: 3),
        onTimeout: () => '',
      );

      if (pageBody.isEmpty) return null;

      // 1. Direct video tag check (ignore mirror/download links like shavetape or tpead)
      final sourceMatch = RegExp(r'''<(?:source|video)[^>]+(?:src|data-src)=["']([^"']+\.(?:mp4|m3u8)[^"']*)["']''', caseSensitive: false).firstMatch(pageBody);
      if (sourceMatch != null) {
        final cand = sourceMatch.group(1) ?? '';
        if (cand.isNotEmpty && !cand.contains('shavetape') && !cand.contains('tpead') && !cand.contains('/ads/')) {
          return cand;
        }
      }

      // 2. Extract LuluStream embed iframe URL
      String embedUrl = '';
      final iframeMatch = RegExp(r'''<iframe[^>]+src=["']([^"']+)["']''', caseSensitive: false).firstMatch(pageBody);
      if (iframeMatch != null) {
        embedUrl = iframeMatch.group(1) ?? '';
      }
      if (embedUrl.isEmpty) {
        final luluRegex = RegExp(r'''https?://(?:www\.)?lulu[a-z0-9.\-_]*/[ed]/([a-zA-Z0-9]+)''', caseSensitive: false).firstMatch(pageBody);
        if (luluRegex != null) {
          embedUrl = 'https://luluvido.com/e/${luluRegex.group(1)}';
        }
      }
      if (embedUrl.isEmpty) return null;

      // ── Step 2: Race embed fetch vs CF embed proxy in parallel ──
      final embedProxy = '${AppConstants.cfWorkerProxyBase}${Uri.encodeComponent(embedUrl)}&referer=${Uri.encodeComponent('https://auntymaza.co.im/')}';
      final Completer<String> embedCompleter = Completer<String>();
      int embedPending = 2;
      void onEmbed(String body) {
        if (!embedCompleter.isCompleted) {
          if (body.isNotEmpty && body.length > 100) {
            embedCompleter.complete(body);
          } else {
            embedPending--;
            if (embedPending <= 0) embedCompleter.complete('');
          }
        }
      }
      http.get(Uri.parse(embedUrl), headers: pageHeaders)
          .timeout(const Duration(milliseconds: 1800))
          .then((r) => onEmbed(r.statusCode == 200 ? r.body : ''))
          .catchError((_) => onEmbed(''));
      http.get(Uri.parse(embedProxy), headers: pageHeaders)
          .timeout(const Duration(milliseconds: 2500))
          .then((r) => onEmbed(r.statusCode == 200 ? r.body : ''))
          .catchError((_) => onEmbed(''));

      final embedBody = await embedCompleter.future.timeout(
        const Duration(seconds: 3),
        onTimeout: () => '',
      );

      if (embedBody.isEmpty) return null;

      // ── Step 3: Unpack Dean Edwards + extract stream URL ──
      final unpacked = unpackDeanEdwards(embedBody);
      final m3u8Match = RegExp(r'''https?://[^\s"'\\]+?\.(?:m3u8|mp4)[^\s"'\\]*''', caseSensitive: false).firstMatch(unpacked) ??
          RegExp(r'''https?://[^\s"'\\]+?\.(?:m3u8|mp4)[^\s"'\\]*''', caseSensitive: false).firstMatch(embedBody);
      if (m3u8Match != null) {
        final rawStream = m3u8Match.group(0)!;
        if (rawStream.contains('tnmr.org') || rawStream.contains('luluvido') || rawStream.contains('luluvdo')) {
          return '${AppConstants.cfWorkerProxyBase}${Uri.encodeComponent(rawStream)}&referer=${Uri.encodeComponent('https://luluvido.com/')}';
        }
        return rawStream;
      }
    } catch (e) {
      debugPrint("AuntyMaza resolveStreamFast error: $e");
    }
    return null;
  }

  /// Seamlessly extracts stream and plays in the in-app video player (Instant 0ms launch)
  Future<void> playVideo(
    BuildContext context, {
    required AuntyMazaVideoItem video,
    AuntyMazaVideoDetail? detail,
    List<AuntyMazaVideoItem>? playlist,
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

  // ── 6. SAVE TO USER SAVED LINKS ───────────────────────────────────────────

  /// Save video to user's saved library
  Future<bool> saveToSavedLinks(BuildContext context, AuntyMazaVideoItem video, {String? streamUrl}) async {
    final linkProv = Provider.of<LinkProvider>(context, listen: false);
    final authProv = Provider.of<AuthProvider>(context, listen: false);
    final userId = authProv.userModel.uid;

    final link = video.toLinkModel(userId, streamUrl: streamUrl);
    final success = await linkProv.addLink(link);

    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            success ? "Saved to your Library! 🎬" : "Failed to save link",
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
          backgroundColor: success ? const Color(0xFFFF3565) : Colors.redAccent,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
    return success;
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
