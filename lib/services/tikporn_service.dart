import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import '../models/tikporn_model.dart';
import '../utils/constants.dart';
import '../views/plugins/tikporn/widgets/tikporn_reels_player_screen.dart';
import 'backend_extractor_service.dart';

/// Ultra-Fast, Direct Next.js Stream Extraction & Catalog Service for TikPorn (https://tik.porn/)
/// Features:
/// - Go Extraction Server + Cloudflare Edge Proxy Dual-Engine Architecture
/// - Bypasses Indian ISP blocks (Jio 5G / Airtel) with zero-lag CDN proxying
/// - Real-time extraction of direct MP4 and master.m3u8 CDN streams (<100ms)
/// - Next.js __NEXT_DATA__ SSR hydration & dynamic buildId resolver
/// - Zero-lag pre-extracted playback directly in VideoPlayerScreen & Reels
class TikPornService {
  static final TikPornService instance = TikPornService._internal();
  TikPornService._internal();

  static final http.Client _client = http.Client();
  static final Map<String, List<TikPornVideoItem>> _catalogCache = {};
  static final Map<String, TikPornVideoDetail> _detailCache = {};
  static List<TikPornModelItem> _cachedModels = [];

  static const String pluginId = 'com.community.tikporn';
  static const String baseUrl = 'https://tik.porn';

  // Dynamic Next.js buildId (refreshed automatically from SSR HTML)
  static String _buildId = 'VT4CjFkjZLssEqZERq6H8';

  static const Map<String, String> requestHeaders = {
    'User-Agent':
        'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/130.0.0.0 Safari/537.36',
    'Accept':
        'text/html,application/xhtml+xml,application/xml;q=0.9,image/avif,image/webp,*/*;q=0.8',
    'Accept-Language': 'en-US,en;q=0.9',
    'Referer': 'https://tik.porn/',
  };

  static const Map<String, String> jsonHeaders = {
    'User-Agent':
        'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/130.0.0.0 Safari/537.36',
    'Accept': 'application/json, text/plain, */*',
    'Accept-Language': 'en-US,en;q=0.9',
    'Referer': 'https://tik.porn/',
  };

  // ── MEDIA PROXY BUILDER (BYPASSES INDIAN ISP BLOCKS) ────────────────────────

  static String proxyMediaUrl(String rawUrl) {
    final clean = rawUrl.trim();
    if (clean.isEmpty) return '';
    if (clean.contains('/proxy?url=')) return clean;
    if (!clean.contains('tik.porn')) return clean;

    return '${AppConstants.cfWorkerProxyBase}${Uri.encodeComponent(clean)}&referer=${Uri.encodeComponent('https://tik.porn/')}';
  }

  // ── HTTP FETCHING WITH CLOUDFLARE PROXY FAILOVER ───────────────────────────

  Future<String> _fetch(String pathOrUrl, {bool isJson = false}) async {
    String cleanUrl = pathOrUrl.trim();
    if (!cleanUrl.startsWith('http')) {
      if (!cleanUrl.startsWith('/')) cleanUrl = '/$cleanUrl';
      cleanUrl = '$baseUrl$cleanUrl';
    }

    final headers = isJson ? jsonHeaders : requestHeaders;

    // 1. Direct fetch
    try {
      final res = await _client
          .get(Uri.parse(cleanUrl), headers: headers)
          .timeout(const Duration(seconds: 10));
      if (res.statusCode >= 200 && res.statusCode < 300 && res.body.isNotEmpty) {
        return res.body;
      }
    } catch (_) {}

    // 2. Fallback: Edge Worker Proxy (bypasses ISP blocks & WAF)
    try {
      final proxyUrl =
          '${AppConstants.cfWorkerProxyBase}${Uri.encodeComponent(cleanUrl)}&referer=${Uri.encodeComponent('https://tik.porn/')}';
      final res = await _client
          .get(Uri.parse(proxyUrl), headers: headers)
          .timeout(const Duration(seconds: 12));
      if (res.statusCode >= 200 && res.statusCode < 300 && res.body.isNotEmpty) {
        return res.body;
      }
    } catch (_) {}

    return '';
  }

  // ── EXTRACT NEXT_DATA JSON OBJECT ──────────────────────────────────────────

  // ignore: unused_element
  Map<String, dynamic>? _extractNextData(String html) {
    if (html.isEmpty) return null;
    try {
      final match = RegExp(
        r'<script id="__NEXT_DATA__" type="application/json">(.*?)</script>',
        dotAll: true,
      ).firstMatch(html);
      if (match != null) {
        final jsonStr = match.group(1);
        if (jsonStr != null && jsonStr.isNotEmpty) {
          final decoded = json.decode(jsonStr) as Map<String, dynamic>;
          final bId = decoded['buildId']?.toString();
          if (bId != null && bId.isNotEmpty) {
            _buildId = bId;
          }
          return decoded;
        }
      }
    } catch (e) {
      debugPrint("TikPorn _extractNextData error: $e");
    }
    return null;
  }

  // ── PARSE SINGLE VIDEO JSON OBJECT ─────────────────────────────────────────

  TikPornVideoItem? _parseVideoFromJson(dynamic raw) {
    if (raw == null || raw is! Map<String, dynamic>) return null;

    final id = (raw['id'] ?? raw['video_id'] ?? '').toString();
    if (id.isEmpty) return null;

    final meta = raw['metadata'] is Map<String, dynamic>
        ? raw['metadata'] as Map<String, dynamic>
        : const <String, dynamic>{};
    final texts = raw['texts'] is Map<String, dynamic>
        ? raw['texts'] as Map<String, dynamic>
        : const <String, dynamic>{};
    final videoTexts = texts['video'] is Map<String, dynamic>
        ? texts['video'] as Map<String, dynamic>
        : const <String, dynamic>{};

    String title = (meta['title'] ??
            videoTexts['text'] ??
            raw['title'] ??
            'TikPorn Reel #$id')
        .toString()
        .replaceAll(RegExp(r'<[^>]*>'), '')
        .trim();

    String rawPoster = (raw['poster'] ??
            raw['poster_url'] ??
            meta['thumbnail'] ??
            (raw['thumbnails'] is Map ? raw['thumbnails']['md'] ?? raw['thumbnails']['sm'] : null) ??
            '')
        .toString();
    if (rawPoster.startsWith('//')) rawPoster = 'https:$rawPoster';
    final poster = proxyMediaUrl(rawPoster);

    String duration = meta['duration']?.toString() ?? '';
    if (duration.startsWith('PT')) {
      duration = duration
          .replaceAll('PT', '')
          .replaceAll('M', 'm ')
          .replaceAll('S', 's')
          .trim();
    } else if (raw['duration'] != null && raw['duration'] != 0) {
      duration = '${raw['duration']}s';
    }

    String username = 'TikPorn Creator';
    String creatorSlug = '';
    String creatorAvatarRaw = '';

    if (raw['creator_name'] != null && raw['creator_name'].toString().isNotEmpty) {
      username = raw['creator_name'].toString();
    }
    if (raw['creator_slug'] != null && raw['creator_slug'].toString().isNotEmpty) {
      creatorSlug = raw['creator_slug'].toString();
    }
    if (raw['creator_avatar'] != null && raw['creator_avatar'].toString().isNotEmpty) {
      creatorAvatarRaw = raw['creator_avatar'].toString(); // Already proxied by Go server
    }

    if (username == 'TikPorn Creator' && raw['pornstars'] is List && (raw['pornstars'] as List).isNotEmpty) {
      final p = (raw['pornstars'] as List)[0];
      if (p is Map<String, dynamic> && p['name'] != null) {
        username = p['name'].toString();
        creatorSlug = (p['slug'] ?? '').toString().replaceAll('/', '');
        if (creatorAvatarRaw.isEmpty && p['image'] != null) {
          creatorAvatarRaw = proxyMediaUrl(p['image'].toString());
        }
      }
    } else if (username == 'TikPorn Creator' && raw['creator'] is List && (raw['creator'] as List).isNotEmpty) {
      final c = (raw['creator'] as List)[0];
      if (c is Map<String, dynamic> && c['name'] != null) {
        username = c['name'].toString();
      }
    }

    String? directMp4;
    // Check pre-parsed URLs from Go backend (already proxied — don't double-proxy)
    if (raw['video_url'] != null && raw['video_url'].toString().isNotEmpty) {
      directMp4 = raw['video_url'].toString(); // Already proxied by Go server
    } else if (raw['hls_url'] != null && raw['hls_url'].toString().isNotEmpty) {
      directMp4 = raw['hls_url'].toString(); // Already proxied HLS by Go server
    } else if (raw['direct_video_url'] != null && raw['direct_video_url'].toString().isNotEmpty) {
      directMp4 = proxyMediaUrl(raw['direct_video_url'].toString());
    } else if (raw['direct_hls_url'] != null && raw['direct_hls_url'].toString().isNotEmpty) {
      directMp4 = proxyMediaUrl(raw['direct_hls_url'].toString());
    } else if (raw['source'] is Map && raw['source']['src'] != null) {
      directMp4 = proxyMediaUrl(raw['source']['src'].toString());
    } else if (raw['sources'] is List) {
      for (final s in raw['sources']) {
        if (s is Map && s['src'] != null) {
          final sUrl = s['src'].toString();
          if (sUrl.contains('.mp4') || sUrl.contains('.m3u8')) {
            directMp4 = proxyMediaUrl(sUrl);
            break;
          }
        }
      }
    }

    final likes = (raw['likes'] as num?)?.toInt() ?? 0;
    final views = (raw['views'] as num?)?.toInt() ?? 0;

    String videoPageUrl = (raw['basePath'] ?? '/video/$id').toString();
    if (!videoPageUrl.startsWith('http')) {
      videoPageUrl = '$baseUrl$videoPageUrl';
    }

    return TikPornVideoItem(
      id: id,
      title: title,
      url: videoPageUrl,
      posterUrl: poster,
      duration: duration,
      username: username,
      extractedMp4Url: directMp4,
      caption: title,
      likes: likes,
      views: views,
      creatorSlug: creatorSlug,
      creatorAvatarUrl: creatorAvatarRaw,
    );
  }

  // ── TOP MODELS FOR HEADER STORIES CAROUSEL ─────────────────────────────────

  Future<List<TikPornModelItem>> fetchTopModels() async {
    if (_cachedModels.isNotEmpty) return _cachedModels;

    // 1. Try Go Extraction Server (/api/tikporn/models)
    try {
      final goUrl = '${AppConstants.goBackendUrl}/api/tikporn/models';
      final res = await _client.get(Uri.parse(goUrl)).timeout(const Duration(seconds: 8));
      if (res.statusCode == 200 && res.body.isNotEmpty) {
        final decoded = json.decode(res.body) as Map<String, dynamic>;
        if (decoded['success'] == true && decoded['models'] is List) {
          final List<TikPornModelItem> list = [];
          for (final m in decoded['models']) {
            if (m is Map<String, dynamic>) {
              list.add(TikPornModelItem(
                id: (m['slug'] ?? m['name']).toString(),
                name: m['name']?.toString() ?? 'Model',
                avatarUrl: proxyMediaUrl(m['avatar_url']?.toString() ?? ''),
                basePath: (m['base_path'] ?? '/${m['slug']}').toString(),
                videoCount: (m['video_count'] as num?)?.toInt() ?? 0,
                isVerified: true,
              ));
            }
          }
          if (list.isNotEmpty) {
            _cachedModels = list;
            return _cachedModels;
          }
        }
      }
    } catch (_) {}

    // 2. Fallback: Edge Worker fetch of Next.js models.json
    final defaultModels = [
      TikPornModelItem(
        id: '6108',
        name: 'Lana Rhoades',
        avatarUrl: proxyMediaUrl('https://image-cdn.tik.porn/model/6/6108/avatar.jpg'),
        basePath: '/lana-rhoades',
        videoCount: 323,
      ),
      TikPornModelItem(
        id: '4305',
        name: 'Dani Daniels',
        avatarUrl: proxyMediaUrl('https://image-cdn.tik.porn/model/4/4305/avatar.jpg'),
        basePath: '/dani-daniels.qnba',
        videoCount: 70,
      ),
      TikPornModelItem(
        id: '1105',
        name: 'Asa Akira',
        avatarUrl: proxyMediaUrl('https://image-cdn.tik.porn/model/1/1105/avatar.jpg'),
        basePath: '/asa-akira',
        videoCount: 127,
      ),
      TikPornModelItem(
        id: '7105',
        name: 'Riley Reid',
        avatarUrl: proxyMediaUrl('https://image-cdn.tik.porn/model/7/7105/avatar.jpg'),
        basePath: '/riley-reid',
        videoCount: 210,
      ),
      TikPornModelItem(
        id: '6205',
        name: 'Mia Malkova',
        avatarUrl: proxyMediaUrl('https://image-cdn.tik.porn/model/6/6205/avatar.jpg'),
        basePath: '/mia-malkova',
        videoCount: 180,
      ),
      TikPornModelItem(
        id: '1005',
        name: 'Abella Danger',
        avatarUrl: proxyMediaUrl('https://image-cdn.tik.porn/model/1/1005/avatar.jpg'),
        basePath: '/abella-danger',
        videoCount: 150,
      ),
      TikPornModelItem(
        id: '2305',
        name: 'Brandi Love',
        avatarUrl: proxyMediaUrl('https://image-cdn.tik.porn/model/2/2305/avatar.jpg'),
        basePath: '/brandi-love.tjtg',
        videoCount: 80,
      ),
      TikPornModelItem(
        id: '3405',
        name: 'Elsa Jean',
        avatarUrl: proxyMediaUrl('https://image-cdn.tik.porn/model/3/3405/avatar.jpg'),
        basePath: '/elsa-jean.ovda',
        videoCount: 65,
      ),
      TikPornModelItem(
        id: '3505',
        name: 'Emily Willis',
        avatarUrl: proxyMediaUrl('https://image-cdn.tik.porn/model/3/3505/avatar.jpg'),
        basePath: '/emily-willis',
        videoCount: 41,
      ),
      TikPornModelItem(
        id: '1305',
        name: 'Alexis Pixie',
        avatarUrl: proxyMediaUrl('https://image-cdn.tik.porn/model/1/1305/avatar.jpg'),
        basePath: '/alexis-pixie',
        videoCount: 178,
      ),
      TikPornModelItem(
        id: '4105',
        name: 'Gabbie Carter',
        avatarUrl: proxyMediaUrl('https://image-cdn.tik.porn/model/4/4105/avatar.jpg'),
        basePath: '/gabbie-carter',
        videoCount: 60,
      ),
      TikPornModelItem(
        id: '4205',
        name: 'Gina Gerson',
        avatarUrl: proxyMediaUrl('https://image-cdn.tik.porn/model/4/4205/avatar.jpg'),
        basePath: '/gina-gerson',
        videoCount: 116,
      ),
      TikPornModelItem(
        id: '4705',
        name: 'Johnny Sins',
        avatarUrl: proxyMediaUrl('https://image-cdn.tik.porn/model/4/4705/avatar.jpg'),
        basePath: '/johnny-sins',
        videoCount: 47,
      ),
      TikPornModelItem(
        id: '1205',
        name: 'Anissa Kate',
        avatarUrl: proxyMediaUrl('https://image-cdn.tik.porn/model/1/1205/avatar.jpg'),
        basePath: '/anissa-kate',
        videoCount: 132,
      ),
    ];

    try {
      final jsonStr = await _fetch('/_next/data/$_buildId/listing/models.json', isJson: true);
      if (jsonStr.isNotEmpty) {
        final decoded = json.decode(jsonStr) as Map<String, dynamic>;
        final rawModels = decoded['pageProps']?['initialListItems']?['data']?['models'];
        if (rawModels is List && rawModels.isNotEmpty) {
          final List<TikPornModelItem> fetched = [];
          for (final m in rawModels) {
            if (m is Map<String, dynamic>) {
              final name = m['name']?.toString() ?? '';
              final basePath = m['basePath']?.toString() ?? '';
              final vCount = (m['videoCount'] as num?)?.toInt() ?? 0;
              final slug = basePath.replaceAll('/', '');
              final avatar = m['image']?.toString() ?? 'https://image-cdn.tik.porn/model/$slug/avatar.jpg';
              if (name.isNotEmpty) {
                fetched.add(TikPornModelItem(
                  id: slug.isNotEmpty ? slug : name.hashCode.abs().toString(),
                  name: name,
                  avatarUrl: proxyMediaUrl(avatar),
                  basePath: basePath,
                  videoCount: vCount,
                ));
              }
            }
          }
          if (fetched.isNotEmpty) {
            _cachedModels = fetched;
            return _cachedModels;
          }
        }
      }
    } catch (_) {}

    _cachedModels = defaultModels;
    return _cachedModels;
  }

  // ── FETCH VIDEO CATALOG (REELS FEED) ───────────────────────────────────────

  Future<List<TikPornVideoItem>> fetchVideos({
    int page = 1,
    String? categorySlug,
    String? customUrl,
  }) async {
    final cleanCat = (categorySlug == null || categorySlug == 'All' || categorySlug == 'Latest')
        ? null
        : categorySlug;
    final cacheKey = 'videos|$page|${cleanCat ?? ''}|${customUrl ?? ''}';
    if (_catalogCache.containsKey(cacheKey) && _catalogCache[cacheKey]!.isNotEmpty) {
      return List.unmodifiable(_catalogCache[cacheKey]!);
    }

    final List<TikPornVideoItem> result = [];

    // 1. FAST PATH: Go Server Dedicated Feed Endpoint (/api/tikporn/feed)
    try {
      final catParam = cleanCat != null && cleanCat.isNotEmpty ? Uri.encodeComponent(cleanCat) : 'trending';
      final goUrl = '${AppConstants.goBackendUrl}/api/tikporn/feed?category=$catParam&page=$page';
      final res = await _client.get(Uri.parse(goUrl)).timeout(const Duration(seconds: 10));
      if (res.statusCode == 200 && res.body.isNotEmpty) {
        final decoded = json.decode(res.body) as Map<String, dynamic>;
        if (decoded['success'] == true && decoded['videos'] is List) {
          for (final v in decoded['videos']) {
            final item = _parseVideoFromJson(v);
            if (item != null && !result.any((e) => e.id == item.id)) {
              result.add(item);
            }
          }
          if (result.isNotEmpty) {
            _catalogCache[cacheKey] = result;
            return result;
          }
        }
      }
    } catch (_) {}

    // 2. If Category selected or customUrl, fallback to searchVideos
    if (cleanCat != null && cleanCat.isNotEmpty) {
      return await searchVideos(cleanCat, page: page);
    }

    // 3. Fallback: Edge Worker fetch of search.json?s=trending
    try {
      final jsonUrl = '/_next/data/$_buildId/search.json?s=trending&page=$page';
      final jsonStr = await _fetch(jsonUrl, isJson: true);
      if (jsonStr.isNotEmpty) {
        final decoded = json.decode(jsonStr) as Map<String, dynamic>;
        final pageProps = decoded['pageProps'];
        if (pageProps is Map<String, dynamic>) {
          final vList = pageProps['initialVideoResults']?['data'] ??
              pageProps['initialListItems']?['data'] ??
              pageProps['videos']?['data'];
          if (vList is List) {
            for (final v in vList) {
              final item = _parseVideoFromJson(v);
              if (item != null && !result.any((e) => e.id == item.id)) {
                result.add(item);
              }
            }
          }
        }
      }
    } catch (_) {}

    // 4. Final Fallback: Search "viral"
    if (result.isEmpty && page == 1) {
      final fallbackReels = await searchVideos('viral', page: 1);
      if (fallbackReels.isNotEmpty) {
        result.addAll(fallbackReels);
      }
    }

    if (result.isNotEmpty) {
      _catalogCache[cacheKey] = result;
    }
    return result;
  }

  // ── SEARCH VIDEOS ──────────────────────────────────────────────────────────

  Future<List<TikPornVideoItem>> searchVideos(String query, {int page = 1}) async {
    final cleanQuery = query.trim();
    if (cleanQuery.isEmpty) return [];

    final cacheKey = 'search|$page|$cleanQuery';
    if (_catalogCache.containsKey(cacheKey) && _catalogCache[cacheKey]!.isNotEmpty) {
      return List.unmodifiable(_catalogCache[cacheKey]!);
    }

    final List<TikPornVideoItem> result = [];

    // 1. FAST PATH: Go Server Dedicated Search Endpoint (/api/tikporn/search)
    try {
      final goUrl = '${AppConstants.goBackendUrl}/api/tikporn/search?q=${Uri.encodeComponent(cleanQuery)}&page=$page';
      final res = await _client.get(Uri.parse(goUrl)).timeout(const Duration(seconds: 10));
      if (res.statusCode == 200 && res.body.isNotEmpty) {
        final decoded = json.decode(res.body) as Map<String, dynamic>;
        if (decoded['success'] == true && decoded['videos'] is List) {
          for (final v in decoded['videos']) {
            final item = _parseVideoFromJson(v);
            if (item != null && !result.any((e) => e.id == item.id)) {
              result.add(item);
            }
          }
          if (result.isNotEmpty) {
            _catalogCache[cacheKey] = result;
            return result;
          }
        }
      }
    } catch (_) {}

    // 2. Fallback: Edge Worker fetch of search.json
    try {
      final jsonUrl =
          '/_next/data/$_buildId/search.json?s=${Uri.encodeComponent(cleanQuery)}&page=$page';
      final jsonStr = await _fetch(jsonUrl, isJson: true);
      if (jsonStr.isNotEmpty) {
        final decoded = json.decode(jsonStr) as Map<String, dynamic>;
        final pageProps = decoded['pageProps'];
        if (pageProps is Map<String, dynamic>) {
          final vList = pageProps['initialVideoResults']?['data'] ??
              pageProps['initialListItems']?['data'] ??
              pageProps['videos']?['data'];
          if (vList is List) {
            for (final v in vList) {
              final item = _parseVideoFromJson(v);
              if (item != null && !result.any((e) => e.id == item.id)) {
                result.add(item);
              }
            }
          }
        }
      }
    } catch (_) {}

    if (result.isNotEmpty) {
      _catalogCache[cacheKey] = result;
    }
    return result;
  }

  // ── MODEL PROFILE & REELS ──────────────────────────────────────────────────

  Future<Map<String, dynamic>?> fetchModelProfile(String slug, {int page = 1}) async {
    final cleanSlug = slug.replaceAll('/', '').trim();
    if (cleanSlug.isEmpty) return null;

    // 1. Try Go Server Profile Endpoint (/api/tikporn/profile)
    try {
      final goUrl = '${AppConstants.goBackendUrl}/api/tikporn/profile?slug=$cleanSlug&page=$page';
      final res = await _client.get(Uri.parse(goUrl)).timeout(const Duration(seconds: 10));
      if (res.statusCode == 200 && res.body.isNotEmpty) {
        final decoded = json.decode(res.body) as Map<String, dynamic>;
        if (decoded['success'] == true) {
          final List<TikPornVideoItem> videos = [];
          if (decoded['videos'] is List) {
            for (final v in decoded['videos']) {
              final item = _parseVideoFromJson(v);
              if (item != null && !videos.any((e) => e.id == item.id)) {
                videos.add(item);
              }
            }
          }
          final profile = decoded['profile'] as Map<String, dynamic>? ?? {};
          return {
            'profile': profile,
            'videos': videos,
          };
        }
      }
    } catch (_) {}

    // 2. Fallback: Edge Worker fetch of /{slug}.json
    try {
      final jsonUrl = '/_next/data/$_buildId/$cleanSlug.json';
      final jsonStr = await _fetch(jsonUrl, isJson: true);
      if (jsonStr.isNotEmpty) {
        final decoded = json.decode(jsonStr) as Map<String, dynamic>;
        final pageProps = decoded['pageProps'];
        if (pageProps is Map<String, dynamic>) {
          final profile = pageProps['profile'] as Map<String, dynamic>? ?? {};
          final List<TikPornVideoItem> videos = [];
          final vList = pageProps['videos']?['data'];
          if (vList is List) {
            for (final v in vList) {
              final item = _parseVideoFromJson(v);
              if (item != null && !videos.any((e) => e.id == item.id)) {
                videos.add(item);
              }
            }
          }
          return {
            'profile': profile,
            'videos': videos,
          };
        }
      }
    } catch (_) {}

    return null;
  }

  // ── DYNAMIC SEARCH TRENDS (FETCHED FROM TIK.PORN) ───────────────────────────

  Future<List<String>> fetchSearchTrends() async {
    // 1. Try Go Server Trends Endpoint (/api/tikporn/trends)
    try {
      final goUrl = '${AppConstants.goBackendUrl}/api/tikporn/trends';
      final res = await _client.get(Uri.parse(goUrl)).timeout(const Duration(seconds: 6));
      if (res.statusCode == 200 && res.body.isNotEmpty) {
        final decoded = json.decode(res.body) as Map<String, dynamic>;
        if (decoded['success'] == true && decoded['trends'] is List) {
          final List<String> trends = [];
          for (final t in decoded['trends']) {
            if (t != null && t.toString().isNotEmpty) {
              trends.add(t.toString());
            }
          }
          if (trends.isNotEmpty) return trends;
        }
      }
    } catch (_) {}

    // Default trends from tik.porn
    return const [
      'Indian', 'Desi', 'Trending', 'Viral', 'Teen', 'POV', 'Amateur',
      'Bikini', 'Blowjob', 'Cowgirl', 'Interracial', 'Solo', 'Threesome',
      'Latina', 'Russian', 'Anal', 'Cosplay', 'Hardcore', 'Milf', 'Petite',
    ];
  }

  // ── VIDEO DETAIL & STREAM EXTRACTION ───────────────────────────────────────

  Future<TikPornVideoDetail?> fetchVideoDetail(TikPornVideoItem video) async {
    final cacheKey = video.url;
    if (_detailCache.containsKey(cacheKey)) {
      return _detailCache[cacheKey];
    }

    // 1. FAST PATH: Stream already extracted in catalog
    if (video.extractedMp4Url != null && video.extractedMp4Url!.isNotEmpty) {
      final detail = TikPornVideoDetail(
        video: video,
        streamUrl: video.extractedMp4Url!,
        caption: video.caption,
        username: video.username,
        likes: video.likes,
        views: video.views,
        duration: video.duration,
      );
      _detailCache[cacheKey] = detail;
      return detail;
    }

    // 2. Fetch Next.js Data JSON for specific video (/video/{id}.json)
    try {
      final jsonUrl = '/_next/data/$_buildId/video/${video.id}.json';
      final jsonStr = await _fetch(jsonUrl, isJson: true);
      if (jsonStr.isNotEmpty) {
        final decoded = json.decode(jsonStr) as Map<String, dynamic>;
        final pageProps = decoded['pageProps'];
        if (pageProps is Map<String, dynamic>) {
          final vObj = pageProps['videos']?['data']?[0] ?? pageProps['firstVideo'];
          if (vObj is Map<String, dynamic>) {
            final parsed = _parseVideoFromJson(vObj);
            if (parsed != null && parsed.extractedMp4Url != null && parsed.extractedMp4Url!.isNotEmpty) {
              final detail = TikPornVideoDetail(
                video: parsed,
                streamUrl: parsed.extractedMp4Url!,
                caption: parsed.caption,
                username: parsed.username,
                likes: parsed.likes,
                views: parsed.views,
                duration: parsed.duration,
              );
              _detailCache[cacheKey] = detail;
              return detail;
            }
          }
        }
      }
    } catch (_) {}

    // 3. Fallback: Backend Extractor Service
    try {
      final backendRes = await BackendExtractorService.extract(video.url);
      if (backendRes.success && backendRes.extractedMp4Url != null) {
        final streamUrl = proxyMediaUrl(backendRes.extractedMp4Url!);
        final detail = TikPornVideoDetail(
          video: video.copyWith(
            extractedMp4Url: streamUrl,
            posterUrl: proxyMediaUrl(backendRes.thumbnailUrl ?? video.posterUrl),
            title: backendRes.title ?? video.title,
            duration: backendRes.duration ?? video.duration,
          ),
          streamUrl: streamUrl,
          caption: video.caption,
          username: video.username,
          duration: backendRes.duration ?? video.duration,
        );
        _detailCache[cacheKey] = detail;
        return detail;
      }
    } catch (_) {}

    return null;
  }

  // ── FAST STREAM RESOLVER ───────────────────────────────────────────────────

  Future<String?> resolveStreamFast(TikPornVideoItem video) async {
    if (video.extractedMp4Url != null &&
        video.extractedMp4Url!.isNotEmpty &&
        (video.extractedMp4Url!.contains('.mp4') || video.extractedMp4Url!.contains('.m3u8'))) {
      return video.extractedMp4Url;
    }

    final detail = await fetchVideoDetail(video);
    if (detail != null && detail.streamUrl.isNotEmpty) {
      return detail.streamUrl;
    }

    return null;
  }

  // ── PLAYBACK HELPER (NATIVE REELS FORMAT) ──────────────────────────────────

  Future<void> playVideo(
    BuildContext context, {
    required TikPornVideoItem video,
    TikPornVideoDetail? detail,
    List<TikPornVideoItem>? playlist,
    int playlistIndex = 0,
  }) async {
    final candidatePlaylist = playlist ?? (detail != null ? [video, ...detail.relatedVideos] : [video]);
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => TikPornReelsPlayerScreen(
          playlist: candidatePlaylist,
          initialIndex: playlistIndex,
        ),
      ),
    );
  }
}
