import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:html/parser.dart' as html_parser;
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../models/kamababa_model.dart';
import '../models/link_model.dart';
import '../providers/auth_provider.dart';
import '../providers/link_provider.dart';
import '../views/player/video_player_screen.dart';
import 'backend_extractor_service.dart';
import 'plugin_service.dart';
import 'watch_history_service.dart';

/// Central Core Service for KamaBaba Video Scraping, Direct Stream Resolution & Playback
class KamaBabaService {
  static final KamaBabaService instance = KamaBabaService._internal();
  KamaBabaService._internal();

  static const String pluginId = 'com.community.kamababa';
  static const String defaultBaseUrl = 'https://www.mykamababa.com';

  static const Map<String, String> requestHeaders = {
    'User-Agent':
        'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36',
    'Referer': 'https://www.mykamababa.com/',
    'Accept':
        'text/html,application/xhtml+xml,application/xml;q=0.9,image/avif,image/webp,*/*;q=0.8',
    'Accept-Language': 'en-US,en;q=0.9',
  };

  /// Check whether KamaBaba plugin is installed in PluginService
  bool isInstalled() {
    return PluginService.instance.installedPlugins
        .any((p) => (p.id == pluginId || p.id.contains('kamababa')) && p.isInstalled);
  }

  // ── IN-MEMORY CACHE FOR ULTRA-FAST NAVIGATION & SMOOTH WORKING ─────────────
  final Map<String, List<KamaBabaVideoItem>> _catalogCache = {};
  final Map<String, DateTime> _catalogCacheTime = {};
  static const Duration _cacheTtl = Duration(minutes: 10);
  List<KamaBabaCategory>? _cachedCategories;

  void clearCache() {
    _catalogCache.clear();
    _catalogCacheTime.clear();
    _cachedCategories = null;
  }

  // ── 1. VIDEO CATALOG & FILTERED LISTING ───────────────────────────────────

  /// Fetches videos list with pagination, filters, category or tag
  Future<List<KamaBabaVideoItem>> fetchVideos({
    int page = 1,
    String filter = 'latest',
    String? categorySlug,
    String? tagSlug,
    String? customUrl,
    bool forceRefresh = false,
  }) async {
    String endpointUrl;

    if (customUrl != null && customUrl.isNotEmpty) {
      endpointUrl = customUrl.startsWith('http')
          ? customUrl
          : '$defaultBaseUrl$customUrl';
      if (page > 1 && !endpointUrl.contains('/page/')) {
        endpointUrl = '$endpointUrl/page/$page/';
      }
    } else if (categorySlug != null && categorySlug.isNotEmpty) {
      final cleanSlug = categorySlug.replaceAll('/category/', '').replaceAll('/', '').trim();
      final filterParam = filter.toLowerCase().trim();
      final filterSuffix = (filterParam.isNotEmpty && filterParam != 'latest') ? '?filter=$filterParam' : '';
      endpointUrl = page == 1
          ? '$defaultBaseUrl/category/$cleanSlug/$filterSuffix'
          : '$defaultBaseUrl/category/$cleanSlug/page/$page/$filterSuffix';
    } else if (tagSlug != null && tagSlug.isNotEmpty) {
      final cleanTag = tagSlug.replaceAll('/tag/', '').replaceAll('/', '').trim();
      final filterParam = filter.toLowerCase().trim();
      final filterSuffix = (filterParam.isNotEmpty && filterParam != 'latest') ? '?filter=$filterParam' : '';
      endpointUrl = page == 1
          ? '$defaultBaseUrl/tag/$cleanTag/$filterSuffix'
          : '$defaultBaseUrl/tag/$cleanTag/page/$page/$filterSuffix';
    } else {
      final filterParam = filter.toLowerCase().trim();
      final effectiveFilter = filterParam.isEmpty ? 'latest' : filterParam;
      endpointUrl = page == 1
          ? '$defaultBaseUrl/?filter=$effectiveFilter'
          : '$defaultBaseUrl/page/$page/?filter=$effectiveFilter';
    }

    final cacheKey = endpointUrl;
    if (!forceRefresh && _catalogCache.containsKey(cacheKey)) {
      final cachedAt = _catalogCacheTime[cacheKey];
      if (cachedAt != null && DateTime.now().difference(cachedAt) < _cacheTtl) {
        return List<KamaBabaVideoItem>.from(_catalogCache[cacheKey]!);
      }
    }

    try {
      final res = await http
          .get(Uri.parse(endpointUrl), headers: requestHeaders)
          .timeout(const Duration(seconds: 14));

      if (res.statusCode == 200) {
        final items = _parseVideoCards(res.body);
        if (items.isNotEmpty) {
          _catalogCache[cacheKey] = items;
          _catalogCacheTime[cacheKey] = DateTime.now();
        }
        return items;
      } else {
        debugPrint("KamaBaba fetchVideos failed status: ${res.statusCode} for $endpointUrl");
      }
    } catch (e) {
      debugPrint("KamaBabaService fetchVideos error: $e");
    }
    return [];
  }

  // ── 2. SEARCH VIDEOS ───────────────────────────────────────────────────────

  /// Searches KamaBaba by keyword
  Future<List<KamaBabaVideoItem>> searchVideos(
    String query, {
    int page = 1,
    bool forceRefresh = false,
  }) async {
    final cleanQuery = query.trim();
    if (cleanQuery.isEmpty) return fetchVideos(page: page, forceRefresh: forceRefresh);

    final encoded = Uri.encodeComponent(cleanQuery);
    final searchUrl = page == 1
        ? '$defaultBaseUrl/?s=$encoded'
        : '$defaultBaseUrl/page/$page/?s=$encoded';

    final cacheKey = 'search:$searchUrl';
    if (!forceRefresh && _catalogCache.containsKey(cacheKey)) {
      final cachedAt = _catalogCacheTime[cacheKey];
      if (cachedAt != null && DateTime.now().difference(cachedAt) < _cacheTtl) {
        return List<KamaBabaVideoItem>.from(_catalogCache[cacheKey]!);
      }
    }

    try {
      final res = await http
          .get(Uri.parse(searchUrl), headers: requestHeaders)
          .timeout(const Duration(seconds: 14));

      if (res.statusCode == 200) {
        final items = _parseVideoCards(res.body);
        if (items.isNotEmpty) {
          _catalogCache[cacheKey] = items;
          _catalogCacheTime[cacheKey] = DateTime.now();
        }
        return items;
      }
    } catch (e) {
      debugPrint("KamaBabaService searchVideos error: $e");
    }
    return [];
  }

  /// Fetches recommended videos for in-app video player recommendations
  Future<List<LinkModel>> fetchRecommendedVideos({
    int limit = 20,
    String? pageUrl,
    String? category,
  }) async {
    final List<KamaBabaVideoItem> recItems = [];
    final Set<String> seenUrls = {};

    // 1. If pageUrl is available, try fetching related videos directly from the video's detail page
    if (pageUrl != null && pageUrl.isNotEmpty) {
      try {
        final detail = await fetchVideoDetailByUrl(pageUrl);
        if (detail != null && detail.relatedVideos.isNotEmpty) {
          for (final v in detail.relatedVideos) {
            if (v.url != pageUrl && !seenUrls.contains(v.url)) {
              seenUrls.add(v.url);
              recItems.add(v);
            }
          }
        }
      } catch (e) {
        debugPrint("KamaBabaService fetchRecommendedVideos detail error: $e");
      }
    }

    // 2. If category is available, fetch category videos
    if (recItems.length < limit && category != null && category.isNotEmpty && category.toLowerCase() != 'all') {
      try {
        final matchedCat = defaultCategories.where((c) =>
            c.title.toLowerCase() == category.toLowerCase() ||
            c.slug.toLowerCase() == category.toLowerCase()).firstOrNull;
        final catSlug = matchedCat?.slug ?? category.toLowerCase().replaceAll(' ', '-');
        final catVideos = await fetchVideos(page: 1, categorySlug: catSlug, filter: 'most-viewed');
        for (final v in catVideos) {
          if (v.url != pageUrl && !seenUrls.contains(v.url)) {
            seenUrls.add(v.url);
            recItems.add(v);
            if (recItems.length >= limit) break;
          }
        }
      } catch (e) {
        debugPrint("KamaBabaService fetchRecommendedVideos cat error: $e");
      }
    }

    // 3. Fallback to most-viewed videos
    if (recItems.length < limit) {
      try {
        final popularItems = await fetchVideos(page: 1, filter: 'most-viewed');
        for (final v in popularItems) {
          if (v.url != pageUrl && !seenUrls.contains(v.url)) {
            seenUrls.add(v.url);
            recItems.add(v);
            if (recItems.length >= limit) break;
          }
        }
      } catch (e) {
        debugPrint("KamaBabaService fetchRecommendedVideos popular error: $e");
      }
    }

    // 4. Fallback to latest videos
    if (recItems.length < limit) {
      try {
        final latestItems = await fetchVideos(page: 1, filter: 'latest');
        for (final v in latestItems) {
          if (v.url != pageUrl && !seenUrls.contains(v.url)) {
            seenUrls.add(v.url);
            recItems.add(v);
            if (recItems.length >= limit) break;
          }
        }
      } catch (e) {
        debugPrint("KamaBabaService fetchRecommendedVideos latest error: $e");
      }
    }

    return recItems
        .take(limit)
        .map((v) => v.toLinkModel(
              'kamababa',
              streamUrl: v.directStreamUrl.isNotEmpty ? v.directStreamUrl : null,
              description: v.duration.isNotEmpty ? "${v.duration} • ${v.views} views" : null,
            ))
        .toList();
  }

  // ── 3. PARSE HTML VIDEO CARDS ─────────────────────────────────────────────

  List<KamaBabaVideoItem> _parseVideoCards(String htmlBody) {
    final List<KamaBabaVideoItem> items = [];
    final document = html_parser.parse(htmlBody);

    final articles = document.querySelectorAll('article.thumb-block, article.video-preview-item, .videos-list article');
    final Set<String> seenUrls = {};

    for (final article in articles) {
      final linkElem = article.querySelector('a[href]') ?? article.querySelector('.post-thumbnail a');
      if (linkElem == null) continue;

      var videoUrl = linkElem.attributes['href']?.trim() ?? '';
      if (videoUrl.isEmpty || !videoUrl.startsWith('http')) continue;

      // Skip category or tag links if mixed
      if (videoUrl.contains('/category/') || videoUrl.contains('/categories/') || videoUrl.contains('/tags/')) {
        continue;
      }

      if (seenUrls.contains(videoUrl)) continue;
      seenUrls.add(videoUrl);

      // 1. Title
      String title = '';
      final titleElem = article.querySelector('.entry-header .title') ??
          article.querySelector('.entry-title') ??
          article.querySelector('.title');
      if (titleElem != null) {
        title = titleElem.text.trim();
      }
      if (title.isEmpty) {
        title = linkElem.attributes['title']?.trim() ?? '';
      }
      if (title.isEmpty) {
        final img = article.querySelector('img');
        title = img?.attributes['alt']?.trim() ?? '';
      }
      if (title.isEmpty) {
        final slug = videoUrl.split('/').where((s) => s.isNotEmpty).lastOrNull ?? 'Video';
        title = slug.replaceAll('-', ' ');
      }

      // 2. Thumbnail
      String posterUrl = '';
      final imgElem = article.querySelector('img.video-main-thumb') ?? article.querySelector('img');
      if (imgElem != null) {
        final dataSrc = imgElem.attributes['data-src']?.trim() ?? '';
        final src = imgElem.attributes['src']?.trim() ?? '';
        final dataSrcset = imgElem.attributes['data-srcset']?.trim() ?? '';

        if (dataSrc.isNotEmpty && !dataSrc.startsWith('data:')) {
          posterUrl = dataSrc;
        } else if (src.isNotEmpty && !src.startsWith('data:')) {
          posterUrl = src;
        } else if (dataSrcset.isNotEmpty) {
          final parts = dataSrcset.split(',');
          if (parts.isNotEmpty) {
            posterUrl = parts.first.trim().split(' ').first;
          }
        }
      }

      // 3. Duration & Quality
      String duration = '';
      final durationElem = article.querySelector('.duration') ?? article.querySelector('.post-thumbnail .duration');
      if (durationElem != null) {
        duration = durationElem.text.trim();
      }

      String quality = 'HD';
      final hdElem = article.querySelector('.hd-video');
      if (hdElem != null) {
        quality = hdElem.text.trim().isNotEmpty ? hdElem.text.trim() : 'HD';
      }

      // 4. Views & Rating
      String views = '';
      final viewsElem = article.querySelector('.under-thumb .views') ?? article.querySelector('.views');
      if (viewsElem != null) {
        views = viewsElem.text.trim();
      }

      String rating = '';
      final ratingElem = article.querySelector('.under-thumb .rating') ?? article.querySelector('.rating');
      if (ratingElem != null) {
        rating = ratingElem.text.trim();
      }

      // 5. ID & Classes
      String id = article.attributes['data-post-id'] ?? '';
      if (id.isEmpty) {
        final classes = article.className.split(' ');
        for (final c in classes) {
          if (c.startsWith('post-') && int.tryParse(c.replaceFirst('post-', '')) != null) {
            id = c.replaceFirst('post-', '');
            break;
          }
        }
      }
      if (id.isEmpty) {
        id = videoUrl.hashCode.abs().toString();
      }

      // 5. Direct Stream / Trailer from data-trailer
      final trailer = article.attributes['data-trailer']?.trim() ?? '';
      String directStream = '';
      if (trailer.isNotEmpty && (trailer.contains('.mp4') || trailer.contains('.m3u8'))) {
        directStream = trailer;
      }

      // 6. Categories & Tags from article classes
      final List<String> categories = [];
      final List<String> tags = [];
      for (final c in article.className.split(' ')) {
        if (c.startsWith('category-')) {
          categories.add(c.replaceFirst('category-', '').replaceAll('-', ' '));
        } else if (c.startsWith('tag-')) {
          tags.add(c.replaceFirst('tag-', '').replaceAll('-', ' '));
        }
      }

      items.add(KamaBabaVideoItem(
        id: id,
        title: _cleanTitle(title),
        url: videoUrl,
        posterUrl: posterUrl,
        duration: duration,
        quality: quality,
        views: views,
        rating: rating,
        categories: categories,
        tags: tags,
        directStreamUrl: directStream,
      ));
    }

    return items;
  }

  // ── 4. VIDEO DETAIL & DIRECT STREAM EXTRACTION ────────────────────────────

  /// Fetches video details, direct MP4 stream URL, description, and related videos
  Future<KamaBabaVideoDetail?> fetchVideoDetail(KamaBabaVideoItem video) async {
    return fetchVideoDetailByUrl(video.url, initialVideo: video);
  }

  /// Deeply resolves and extracts direct playable MP4 stream for any KamaBaba URL
  Future<KamaBabaVideoDetail?> fetchVideoDetailByUrl(
    String pageUrl, {
    KamaBabaVideoItem? initialVideo,
  }) async {
    try {
      final res = await http
          .get(Uri.parse(pageUrl), headers: requestHeaders)
          .timeout(const Duration(seconds: 14));

      if (res.statusCode != 200) {
        debugPrint("KamaBaba fetchVideoDetail status: ${res.statusCode} for $pageUrl");
        return null;
      }

      final htmlBody = res.body;
      final document = html_parser.parse(htmlBody);

      // 0. High-Speed Go Backend Stream Extraction (Primary)
      String streamUrl = '';
      try {
        final goResult = await BackendExtractorService.extract(pageUrl)
            .timeout(const Duration(seconds: 4));
        if (goResult.success && goResult.extractedMp4Url != null && goResult.extractedMp4Url!.isNotEmpty) {
          streamUrl = goResult.extractedMp4Url!;
        }
      } catch (e) {
        debugPrint("Go Backend KamaBaba extraction note: $e");
      }

      // 1. Direct Content URL from Schema / OpenGraph meta
      if (streamUrl.isEmpty) {
        final contentUrlMeta = document.querySelector('meta[itemprop="contentUrl"]') ??
            document.querySelector('meta[itemprop="contentURL"]') ??
            document.querySelector('meta[property="og:video"]') ??
            document.querySelector('meta[property="og:video:url"]');
        if (contentUrlMeta != null) {
          final cand = contentUrlMeta.attributes['content']?.trim() ?? '';
          if (cand.isNotEmpty && !cand.contains('/embed/')) {
            streamUrl = cand;
          }
        }
      }

      // 2. Direct Source inside Video Tag
      if (streamUrl.isEmpty) {
        final sourceElem = document.querySelector('video source[src]') ?? document.querySelector('video[src]');
        if (sourceElem != null) {
          streamUrl = sourceElem.attributes['src']?.trim() ?? '';
        }
      }

      // 3. Fallback: Base64 Encoded Player iframe query parameter
      String embedUrl = '';
      if (streamUrl.isEmpty) {
        final iframe = document.querySelector('iframe[data-litespeed-src], iframe[src]');
        if (iframe != null) {
          final iframeSrc = iframe.attributes['data-litespeed-src'] ?? iframe.attributes['src'] ?? '';
          embedUrl = iframeSrc;
          if (iframeSrc.contains('player-x.php?q=')) {
            final encodedQ = iframeSrc.split('player-x.php?q=').last.split('&').first;
            try {
              final decodedQuery = utf8.decode(base64.decode(base64.normalize(encodedQ)));
              // Check for source src inside decoded query
              final srcMatch = RegExp(r"""src(?:%3D|=)["']?([^"'&\s%]+)["']?""", caseSensitive: false)
                  .firstMatch(decodedQuery);
              if (srcMatch != null) {
                streamUrl = Uri.decodeComponent(srcMatch.group(1) ?? '');
              }
            } catch (e) {
              debugPrint("Error decoding player-x iframe base64: $e");
            }
          }
        }
      }

      // 4. Regex fallback for MP4 / m3u8 URL in HTML (cdn.mykamababa.com or wp-content/uploads)
      if (streamUrl.isEmpty) {
        final mp4Match = RegExp(r"""https?:\/\/(?:cdn\.mykamababa\.com|[^\s"'/]+\.mykamababa\.com)[^"'\s]+\.(?:mp4|m3u8)""").firstMatch(htmlBody) ??
            RegExp(r"""https?:\/\/[^"'\s]+\/wp-content\/uploads\/[^"'\s]+\.(?:mp4|m3u8)""").firstMatch(htmlBody);
        if (mp4Match != null) {
          streamUrl = mp4Match.group(0) ?? '';
        }
      }

      // 5. Fallback to initialVideo directStreamUrl if available
      if (streamUrl.isEmpty && initialVideo != null && initialVideo.directStreamUrl.isNotEmpty) {
        streamUrl = initialVideo.directStreamUrl;
      }

      // Proxy stream through Go server if required
      if (streamUrl.isNotEmpty && (streamUrl.contains('phncdn.com') || streamUrl.contains('pornhub') || streamUrl.contains('/stream/'))) {
        streamUrl = BackendExtractorService.getProxiedStreamUrl(streamUrl, referer: pageUrl);
      }

      // 4. Poster / Thumbnail
      String posterUrl = initialVideo?.posterUrl ?? '';
      final thumbMeta = document.querySelector('meta[itemprop="thumbnailUrl"]') ??
          document.querySelector('meta[property="og:image"]');
      if (thumbMeta != null) {
        final p = thumbMeta.attributes['content']?.trim() ?? '';
        if (p.isNotEmpty) posterUrl = p;
      }

      // 5. Title
      String title = initialVideo?.title ?? '';
      final titleElem = document.querySelector('h1[itemprop="name"]') ??
          document.querySelector('.title-views h1') ??
          document.querySelector('h1.entry-title');
      if (titleElem != null && titleElem.text.trim().isNotEmpty) {
        title = _cleanTitle(titleElem.text.trim());
      }

      // 6. Views, Duration, Upload Date, Author
      String views = initialVideo?.views ?? '';
      final viewsElem = document.querySelector('.title-views .views') ?? document.querySelector('.views');
      if (viewsElem != null && viewsElem.text.trim().isNotEmpty) {
        views = viewsElem.text.trim();
      }

      String uploadDate = '';
      final uploadMeta = document.querySelector('meta[itemprop="uploadDate"]');
      if (uploadMeta != null) {
        uploadDate = uploadMeta.attributes['content']?.trim() ?? '';
      }

      String author = 'KamaBaba';
      final authorMeta = document.querySelector('meta[itemprop="author"]');
      if (authorMeta != null && authorMeta.attributes['content']?.isNotEmpty == true) {
        author = authorMeta.attributes['content']!.trim();
      }

      // 7. Description
      String description = '';
      final descElem = document.querySelector('.video-description .desc') ??
          document.querySelector('.video-description p') ??
          document.querySelector('.entry-content p');
      if (descElem != null && descElem.text.trim().isNotEmpty) {
        description = descElem.text.trim();
      } else {
        final descMeta = document.querySelector('meta[itemprop="description"]') ??
            document.querySelector('meta[property="og:description"]');
        if (descMeta != null) {
          description = descMeta.attributes['content']?.trim() ?? '';
        }
      }

      // 8. Tags & Categories
      final List<String> tags = [];
      final tagElements = document.querySelectorAll('.video-tags a[href*="/tag/"], .tags-list a[href*="/tag/"]');
      for (final t in tagElements) {
        final tagText = t.text.trim();
        if (tagText.isNotEmpty && !tags.contains(tagText)) {
          tags.add(tagText);
        }
      }

      final List<String> categories = [];
      final catElements = document.querySelectorAll('.video-tags a[href*="/category/"], .tags-list a[href*="/category/"]');
      for (final c in catElements) {
        final catText = c.text.trim();
        if (catText.isNotEmpty && !categories.contains(catText)) {
          categories.add(catText);
        }
      }

      // 9. Related Videos
      final List<KamaBabaVideoItem> related = [];
      final relatedSection = document.querySelector('.under-video-block') ?? document.querySelector('.related-videos');
      if (relatedSection != null) {
        related.addAll(_parseVideoCards(relatedSection.outerHtml));
      }

      final videoItem = (initialVideo ?? KamaBabaVideoItem(
        id: pageUrl.hashCode.abs().toString(),
        title: title,
        url: pageUrl,
        posterUrl: posterUrl,
        views: views,
        categories: categories,
        tags: tags,
      )).copyWith(
        title: title,
        posterUrl: posterUrl,
        views: views,
        categories: categories.isNotEmpty ? categories : initialVideo?.categories,
        tags: tags.isNotEmpty ? tags : initialVideo?.tags,
        directStreamUrl: streamUrl,
      );

      return KamaBabaVideoDetail(
        video: videoItem,
        streamUrl: streamUrl,
        embedUrl: embedUrl,
        description: description,
        uploadDate: uploadDate,
        author: author,
        tags: tags,
        categories: categories,
        relatedVideos: related,
      );
    } catch (e) {
      debugPrint("KamaBabaService fetchVideoDetail error: $e");
    }
    return null;
  }

  // ── 5. CATEGORIES & TAGS LISTING ──────────────────────────────────────────

  /// Fetches all available categories from KamaBaba
  Future<List<KamaBabaCategory>> fetchCategories({bool forceRefresh = false}) async {
    if (!forceRefresh && _cachedCategories != null && _cachedCategories!.isNotEmpty) {
      return _cachedCategories!;
    }

    const url = '$defaultBaseUrl/categories/';
    try {
      final res = await http
          .get(Uri.parse(url), headers: requestHeaders)
          .timeout(const Duration(seconds: 14));

      if (res.statusCode == 200) {
        final document = html_parser.parse(res.body);
        final List<KamaBabaCategory> cats = [];
        final items = document.querySelectorAll('.categories-list article, .categories-list .thumb-block');

        for (final item in items) {
          final link = item.querySelector('a[href]');
          if (link == null) continue;

          final catUrl = link.attributes['href']?.trim() ?? '';
          if (catUrl.isEmpty) continue;

          final slug = catUrl.replaceAll('/category/', '').replaceAll('/', '').trim();
          final titleElem = item.querySelector('.cat-title') ?? item.querySelector('.entry-header');
          final title = titleElem?.text.trim() ?? (slug.replaceAll('-', ' '));

          String thumb = '';
          final img = item.querySelector('img');
          if (img != null) {
            thumb = img.attributes['data-src'] ?? img.attributes['src'] ?? '';
            if (thumb.startsWith('data:') && img.attributes['data-srcset'] != null) {
              thumb = img.attributes['data-srcset']!.split(',').first.trim().split(' ').first;
            }
          }

          cats.add(KamaBabaCategory(
            slug: slug,
            title: title,
            url: catUrl,
            thumbnailUrl: thumb,
          ));
        }

        if (cats.isNotEmpty) {
          _cachedCategories = cats;
          return cats;
        }
      }
    } catch (e) {
      debugPrint("KamaBabaService fetchCategories error: $e");
    }

    // Default Fallback Categories
    _cachedCategories = defaultCategories;
    return defaultCategories;
  }

  static const List<KamaBabaCategory> defaultCategories = [
    KamaBabaCategory(slug: 'desi', title: 'Desi', url: '$defaultBaseUrl/category/desi/'),
    KamaBabaCategory(slug: 'bhabhi', title: 'Bhabhi', url: '$defaultBaseUrl/category/bhabhi/'),
    KamaBabaCategory(slug: 'aunty', title: 'Aunty', url: '$defaultBaseUrl/category/aunty/'),
    KamaBabaCategory(slug: 'bangla-sex', title: 'Bangla XXX', url: '$defaultBaseUrl/category/bangla-sex/'),
    KamaBabaCategory(slug: 'hardcore', title: 'Hardcore', url: '$defaultBaseUrl/category/hardcore/'),
    KamaBabaCategory(slug: 'hd-sex', title: 'HD Sex', url: '$defaultBaseUrl/category/hd-sex/'),
    KamaBabaCategory(slug: 'actress', title: 'Actress', url: '$defaultBaseUrl/category/actress/'),
    KamaBabaCategory(slug: 'indian-sex', title: 'Indian Sex', url: '$defaultBaseUrl/category/indian-sex/'),
    KamaBabaCategory(slug: 'hindi-sexy-videos', title: 'Hindi Sexy Videos', url: '$defaultBaseUrl/category/hindi-sexy-videos/'),
    KamaBabaCategory(slug: 'anal', title: 'Anal', url: '$defaultBaseUrl/category/anal/'),
    KamaBabaCategory(slug: 'blowjob', title: 'Blowjob', url: '$defaultBaseUrl/category/blowjob/'),
    KamaBabaCategory(slug: 'maid', title: 'Maid', url: '$defaultBaseUrl/category/maid/'),
    KamaBabaCategory(slug: 'lesbian', title: 'Lesbian', url: '$defaultBaseUrl/category/lesbian/'),
    KamaBabaCategory(slug: 'outdoor', title: 'Outdoor', url: '$defaultBaseUrl/category/outdoor/'),
    KamaBabaCategory(slug: 'nude-girls', title: 'Nude Girls', url: '$defaultBaseUrl/category/nude-girls/'),
    KamaBabaCategory(slug: 'bathroom', title: 'Bathroom', url: '$defaultBaseUrl/category/bathroom/'),
    KamaBabaCategory(slug: 'gay', title: 'Gay', url: '$defaultBaseUrl/category/gay/'),
    KamaBabaCategory(slug: 'groupsex', title: 'Groupsex', url: '$defaultBaseUrl/category/groupsex/'),
    KamaBabaCategory(slug: 'desi-hidden-sex', title: 'Desi Hidden Sex', url: '$defaultBaseUrl/category/desi-hidden-sex/'),
    KamaBabaCategory(slug: 'indian', title: 'Indian', url: '$defaultBaseUrl/category/indian/'),
  ];

  // ── 6. PLAYBACK & SAVE TO DATABASE ─────────────────────────────────────────

  /// Seamlessly plays the video in the in-app video player
  Future<void> playVideo(
    BuildContext context, {
    required KamaBabaVideoItem video,
    KamaBabaVideoDetail? detail,
    List<KamaBabaVideoItem>? playlist,
    int playlistIndex = 0,
  }) async {
    String streamUrl = detail?.streamUrl ?? video.directStreamUrl;
    KamaBabaVideoDetail? resolvedDetail = detail;

    if (streamUrl.isEmpty) {
      // Show fast loading dialog while resolving stream
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (_) => const Center(
          child: Card(
            color: Color(0xFF1E1E2C),
            child: Padding(
              padding: EdgeInsets.all(20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircularProgressIndicator(color: Color(0xFFFF6D00)),
                  SizedBox(height: 14),
                  Text("⚡ Extracting HD Stream via Go Engine...", style: TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.bold)),
                ],
              ),
            ),
          ),
        ),
      );

      // 1. Try Go server extraction first
      try {
        final goRes = await BackendExtractorService.extract(video.url)
            .timeout(const Duration(seconds: 4));
        if (goRes.success && goRes.extractedMp4Url != null && goRes.extractedMp4Url!.isNotEmpty) {
          streamUrl = goRes.extractedMp4Url!;
        }
      } catch (e) {
        debugPrint("playVideo Go extraction note: $e");
      }

      // 2. Fallback to fetchVideoDetail
      if (streamUrl.isEmpty) {
        resolvedDetail = await fetchVideoDetail(video);
        if (resolvedDetail != null && resolvedDetail.hasDirectStream) {
          streamUrl = resolvedDetail.streamUrl;
        }
      }

      if (context.mounted) {
        Navigator.of(context, rootNavigator: true).pop(); // dismiss loading
      }

      if (streamUrl.isEmpty && resolvedDetail == null) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text("Direct stream extraction failed. Opening web page..."),
              backgroundColor: Colors.redAccent,
            ),
          );
          openExternalUrl(video.url);
        }
        return;
      }
    }

    if (!context.mounted) return;

    final authProv = Provider.of<AuthProvider>(context, listen: false);
    final userId = authProv.userModel.uid;

    final linkModel = video.toLinkModel(
      userId,
      streamUrl: streamUrl,
      description: resolvedDetail?.description ?? detail?.description,
    );

    // Save to local watch history
    WatchHistoryService.savePosition(
      linkModel.id,
      0,
      link: linkModel,
      isTemp: true,
    );

    // Build playlist from passed playlist OR resolved related videos
    List<LinkModel>? playerPlaylist;
    final candidatePlaylist = playlist ?? resolvedDetail?.relatedVideos ?? detail?.relatedVideos;
    if (candidatePlaylist != null && candidatePlaylist.isNotEmpty) {
      playerPlaylist = candidatePlaylist
          .map((v) => v.toLinkModel(userId, streamUrl: v.directStreamUrl.isNotEmpty ? v.directStreamUrl : null))
          .toList();
      if (!playerPlaylist.any((p) => p.id == linkModel.id || p.originalUrl == linkModel.originalUrl)) {
        playerPlaylist.insert(playlistIndex.clamp(0, playerPlaylist.length), linkModel);
      }
    }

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

  /// Saves a KamaBaba video into the user's permanent Cloudflare database & library
  Future<bool> saveVideoToDatabase(
    BuildContext context,
    KamaBabaVideoItem video, {
    KamaBabaVideoDetail? detail,
  }) async {
    final authProv = Provider.of<AuthProvider>(context, listen: false);
    final linkProv = Provider.of<LinkProvider>(context, listen: false);
    final userId = authProv.userModel.uid;

    final streamUrl = detail?.streamUrl ?? video.directStreamUrl;
    final linkModel = video.toLinkModel(
      userId,
      streamUrl: streamUrl,
      description: detail?.description,
    );

    try {
      final success = await linkProv.addLink(linkModel);
      if (success && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Row(
              children: [
                const Icon(Icons.check_circle_rounded, color: Colors.greenAccent),
                const SizedBox(width: 10),
                Expanded(child: Text("Saved \"${video.title}\" to Library")),
              ],
            ),
            backgroundColor: const Color(0xFF1E1E2C),
            behavior: SnackBarBehavior.floating,
          ),
        );
        return true;
      }
    } catch (e) {
      debugPrint("Error saving KamaBaba video to database: $e");
    }
    return false;
  }

  /// Opens URL in external system browser
  Future<void> openExternalUrl(String url) async {
    final uri = Uri.parse(url);
    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (e) {
      debugPrint("Could not launch $url: $e");
    }
  }

  static String _cleanTitle(String raw) {
    var t = raw
        .replaceAll('&#8211;', '-')
        .replaceAll('&amp;', '&')
        .replaceAll('&#039;', "'")
        .replaceAll('&quot;', '"')
        .replaceAll('&#8217;', "'");
    t = t.replaceAll(RegExp(r'\s*-\s*bitcoin', caseSensitive: false), '');
    t = t.replaceAll(RegExp(r'\s*-\s*KamaBaba', caseSensitive: false), '');
    t = t.replaceAll(RegExp(r'\s*-\s*mykamababa(?:\.com)?', caseSensitive: false), '');
    return t.trim();
  }
}
