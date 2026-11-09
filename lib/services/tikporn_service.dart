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
/// - Dual-Engine Architecture: Go Extraction Server + Direct Next.js SSR Fallback
/// - High-Speed Video Streaming with zero-lag pre-buffering
/// - Full creator profile support (extracts all 40-60+ videos from splitData)
/// - Robust search & trending feed with multi-layer fallback
class TikPornService {
  static final TikPornService instance = TikPornService._internal();
  TikPornService._internal();

  static final http.Client _client = http.Client();
  static final Map<String, List<TikPornVideoItem>> _catalogCache = {};
  static List<TikPornModelItem> _cachedModels = [];

  static const String pluginId = 'com.community.tikporn';
  static const String baseUrl = 'https://tik.porn';

  // Dynamic Next.js buildId (refreshed automatically)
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

  // ── CLEAN MEDIA URL ────────────────────────────────────────────────────────

  static String proxyMediaUrl(String rawUrl) {
    final clean = rawUrl.trim();
    if (clean.isEmpty) return '';
    if (clean.contains('/api/tikporn/image-proxy')) return clean;
    // Route any image from tik.porn / image-cdn through Go backend image proxy so Indian ISPs (Jio 5G) don't block them
    if (clean.contains('tik.porn') || clean.contains('image-cdn') || clean.contains('apiv2.tik.porn')) {
      return '${AppConstants.goBackendUrl}/api/tikporn/image-proxy?url=${Uri.encodeComponent(clean)}';
    }
    return clean;
  }

  // ── HTTP FETCHING (DIRECT FIRST, GO BACKEND PROXY FALLBACK) ────────────────

  Future<String> _fetch(String pathOrUrl, {bool isJson = false}) async {
    String cleanUrl = pathOrUrl.trim();
    if (!cleanUrl.startsWith('http')) {
      if (!cleanUrl.startsWith('/')) cleanUrl = '/$cleanUrl';
      cleanUrl = '$baseUrl$cleanUrl';
    }

    final headers = isJson ? jsonHeaders : requestHeaders;

    // 1. Direct fetch with browser headers
    try {
      final res = await _client
          .get(Uri.parse(cleanUrl), headers: headers)
          .timeout(const Duration(seconds: 10));
      if (res.statusCode >= 200 && res.statusCode < 300 && res.body.isNotEmpty) {
        return res.body;
      }
    } catch (_) {}

    // 2. Go Backend proxy fallback
    try {
      final proxyUrl =
          '${AppConstants.goBackendUrl}/api/proxy?url=${Uri.encodeComponent(cleanUrl)}&referer=${Uri.encodeComponent('https://tik.porn/')}';
      final res = await _client
          .get(Uri.parse(proxyUrl), headers: headers)
          .timeout(const Duration(seconds: 12));
      if (res.statusCode >= 200 && res.statusCode < 300 && res.body.isNotEmpty) {
        return res.body;
      }
    } catch (_) {}

    return '';
  }

  // ── EXTRACT NEXT_DATA JSON OBJECT ─────────────────────────────────────────

  Map<String, dynamic>? _extractNextData(String html) {
    if (html.isEmpty) return null;
    try {
      final match = RegExp(
        r'<script id="__NEXT_DATA__"[^>]*>(.*?)</script>',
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

  // ── PARSE ALL VIDEOS FROM PAGEPROPS ────────────────────────────────────────

  List<TikPornVideoItem> _extractVideosFromProps(Map<String, dynamic> pageProps) {
    final List<TikPornVideoItem> items = [];
    final Set<String> seenIDs = {};

    void addRawList(dynamic list) {
      if (list is! List) return;
      for (final raw in list) {
        if (raw is Map<String, dynamic>) {
          // Direct item
          final item = _parseVideoFromJson(raw);
          if (item != null && item.id.isNotEmpty && !seenIDs.contains(item.id)) {
            seenIDs.add(item.id);
            items.add(item);
          }
          // Sub-videos in search / category results
          if (raw['videos'] is List) {
            final groupName = (raw['name'] ?? raw['title'] ?? '').toString();
            final groupType = (raw['type'] ?? '').toString();
            final groupAvatar = (raw['image'] ?? raw['avatar'] ?? '').toString();
            final groupSlug = (raw['slug'] ?? raw['basePath'] ?? '').toString();

            for (final sub in raw['videos']) {
              if (sub is Map<String, dynamic>) {
                final enriched = Map<String, dynamic>.from(sub);
                if (enriched['title'] == null || enriched['title'].toString().isEmpty) {
                  if (groupName.isNotEmpty) {
                    enriched['title'] = groupName;
                  }
                }
                if (groupType == 'CREATOR' || groupType == 'PORNSTAR' || groupType == 'USER' || groupType == 'MODEL') {
                  if (enriched['creator_name'] == null || enriched['creator_name'].toString().isEmpty) {
                    enriched['creator_name'] = groupName;
                    enriched['creator_slug'] = groupSlug.replaceAll('/', '');
                    enriched['creator_avatar'] = groupAvatar;
                  }
                } else if (groupName.isNotEmpty) {
                  if (enriched['group_name'] == null) {
                    enriched['group_name'] = groupName;
                  }
                  if (enriched['creator_name'] == null || enriched['creator_name'].toString().isEmpty) {
                    enriched['creator_name'] = groupName;
                    enriched['creator_slug'] = groupSlug.replaceAll('/', '');
                  }
                }

                final sItem = _parseVideoFromJson(enriched);
                if (sItem != null && sItem.id.isNotEmpty && !seenIDs.contains(sItem.id)) {
                  seenIDs.add(sItem.id);
                  items.add(sItem);
                }
              }
            }
          }
        }
      }
    }

    // 1. splitData.left.data & splitData.right.data (Primary creator & feed source)
    final splitData = pageProps['splitData'];
    if (splitData is Map<String, dynamic>) {
      if (splitData['left'] is Map) {
        addRawList(splitData['left']['data']);
      }
      if (splitData['right'] is Map) {
        addRawList(splitData['right']['data']);
      }
    }

    // 2. initialResults.data (Search results)
    final initResults = pageProps['initialResults'];
    if (initResults is Map<String, dynamic>) {
      addRawList(initResults['data']);
    }

    // 3. initialVideoResults.data
    final initVidResults = pageProps['initialVideoResults'];
    if (initVidResults is Map<String, dynamic>) {
      addRawList(initVidResults['data']);
    }

    // 4. initialRelatedVideos.data (Home page & Video pages)
    final initRelated = pageProps['initialRelatedVideos'];
    if (initRelated is Map<String, dynamic>) {
      addRawList(initRelated['data']);
    }

    // 5. firstVideo
    final firstVideo = pageProps['firstVideo'];
    if (firstVideo is Map<String, dynamic>) {
      final item = _parseVideoFromJson(firstVideo);
      if (item != null && item.id.isNotEmpty && !seenIDs.contains(item.id)) {
        seenIDs.add(item.id);
        items.add(item);
      }
    }

    // 6. videos.data
    final videosObj = pageProps['videos'];
    if (videosObj is Map<String, dynamic>) {
      addRawList(videosObj['data']);
    }

    // 7. initialProfileVideos.data
    final initProfileVideos = pageProps['initialProfileVideos'];
    if (initProfileVideos is Map<String, dynamic>) {
      addRawList(initProfileVideos['data']);
    }

    // 8. initialListItems.data
    final initList = pageProps['initialListItems'];
    if (initList is Map<String, dynamic>) {
      addRawList(initList['data']);
    }

    return items;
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

    String title = '';
    if (meta['title'] != null && meta['title'].toString().isNotEmpty) {
      title = meta['title'].toString();
    } else if (raw['title'] != null && raw['title'].toString().isNotEmpty) {
      title = raw['title'].toString();
    } else if (videoTexts['parsed_text'] != null && videoTexts['parsed_text'].toString().isNotEmpty) {
      title = videoTexts['parsed_text'].toString();
    } else if (videoTexts['text'] != null &&
        videoTexts['text'].toString().isNotEmpty &&
        !videoTexts['text'].toString().contains('@{{')) {
      title = videoTexts['text'].toString();
    } else if (texts['profile'] is Map) {
      final prof = texts['profile'] as Map<String, dynamic>;
      if (prof['user'] is Map && prof['user']['default'] is Map) {
        title = (prof['user']['default']['text'] ?? '').toString();
      }
    }

    if (title.isEmpty && raw['action'] is Map && raw['action']['name'] != null) {
      title = raw['action']['name'].toString();
    }
    if (title.isEmpty && raw['producer'] is Map && raw['producer']['name'] != null) {
      title = raw['producer']['name'].toString();
    }
    if (title.isEmpty && raw['group_name'] != null) {
      title = raw['group_name'].toString();
    }
    if (title.isEmpty) {
      title = 'Trending Reel #$id';
    }

    title = title
        .replaceAll(RegExp(r'<[^>]*>'), '')
        .replaceAll(' | Tik.Porn', '')
        .replaceAll('| Tik.Porn', '')
        .replaceAll('Tik.Porn', '')
        .trim();

    String rawPoster = (raw['poster'] ??
            raw['poster_url'] ??
            raw['thumbnail_url'] ??
            raw['medium_thumb'] ??
            raw['small_thumb'] ??
            meta['thumbnail'] ??
            (raw['thumbnails'] is Map
                ? raw['thumbnails']['md'] ?? raw['thumbnails']['sm']
                : null) ??
            '')
        .toString();

    if (rawPoster.isEmpty && id.length >= 4) {
      final prefix = id.substring(0, 4);
      rawPoster = 'https://image-cdn.tik.porn/video/$prefix/$id/poster.jpg?ver=2';
    }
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
      final dNum = (raw['duration'] as num).toInt();
      if (dNum >= 60) {
        final m = dNum ~/ 60;
        final s = dNum % 60;
        duration = '${m}m ${s}s';
      } else {
        duration = '${dNum}s';
      }
    }

    String username = 'TikPorn Creator';
    String creatorSlug = '';
    String creatorAvatarRaw = '';

    // 1. Explicit properties from Go Server or JSON
    if (raw['creator_name'] != null && raw['creator_name'].toString().isNotEmpty) {
      username = raw['creator_name'].toString();
    }
    if (raw['creator_slug'] != null && raw['creator_slug'].toString().isNotEmpty) {
      creatorSlug = raw['creator_slug'].toString();
    }
    if (raw['creator_avatar'] != null && raw['creator_avatar'].toString().isNotEmpty) {
      creatorAvatarRaw = raw['creator_avatar'].toString();
    }

    // 2. Check "user" object (Solo/Amateur Creators like reiraqx)
    if (username == 'TikPorn Creator' && raw['user'] is Map<String, dynamic>) {
      final u = raw['user'] as Map<String, dynamic>;
      if (u['name'] != null && u['name'].toString().isNotEmpty) {
        username = u['name'].toString();
      }
      if (u['slug'] != null && u['slug'].toString().isNotEmpty) {
        creatorSlug = u['slug'].toString().replaceAll('/', '');
      }
      if (creatorAvatarRaw.isEmpty && u['image'] != null) {
        creatorAvatarRaw = u['image'].toString();
      }
    }

    // 3. Check "creator" array
    if (username == 'TikPorn Creator' && raw['creator'] is List && (raw['creator'] as List).isNotEmpty) {
      final c = (raw['creator'] as List)[0];
      if (c is Map<String, dynamic>) {
        if (c['name'] != null && c['name'].toString().isNotEmpty) {
          username = c['name'].toString();
        }
        if (creatorSlug.isEmpty && c['slug'] != null) {
          creatorSlug = c['slug'].toString().replaceAll('/', '');
        }
        if (creatorAvatarRaw.isEmpty && c['image'] != null) {
          creatorAvatarRaw = c['image'].toString();
        }
      }
    }

    // 4. Check "pornstars" array
    if (username == 'TikPorn Creator' && raw['pornstars'] is List && (raw['pornstars'] as List).isNotEmpty) {
      final p = (raw['pornstars'] as List)[0];
      if (p is Map<String, dynamic>) {
        if (p['name'] != null && p['name'].toString().isNotEmpty) {
          username = p['name'].toString();
        }
        if (creatorSlug.isEmpty && p['slug'] != null) {
          creatorSlug = p['slug'].toString().replaceAll('/', '');
        }
        if (creatorAvatarRaw.isEmpty && p['image'] != null) {
          creatorAvatarRaw = p['image'].toString();
        }
      }
    }

    // 4b. Check "producer" object (e.g. Evil Angel, Brazzers)
    if ((username == 'TikPorn Creator' || creatorAvatarRaw.isEmpty) && raw['producer'] is Map<String, dynamic>) {
      final prod = raw['producer'] as Map<String, dynamic>;
      if (prod['name'] != null && prod['name'].toString().isNotEmpty) {
        username = prod['name'].toString();
      }
      if (creatorSlug.isEmpty && prod['slug'] != null) {
        creatorSlug = prod['slug'].toString().replaceAll('/', '');
      }
      if (creatorAvatarRaw.isEmpty && prod['image'] != null) {
        creatorAvatarRaw = prod['image'].toString();
      }
    }

    // 4c. Check if title has "Creator : Action" structure
    if (username == 'TikPorn Creator' && title.contains(':')) {
      final parts = title.split(':');
      final cand = parts[0].trim();
      if (cand.length >= 2 && cand.length <= 30 && !cand.toLowerCase().contains('reel')) {
        username = cand;
        if (creatorSlug.isEmpty) {
          creatorSlug = cand.toLowerCase().replaceAll(' ', '_');
        }
      }
    }

    // 5. Deduce from first word of title if still default (e.g. "HelgaXO Sextoys...")
    if (username == 'TikPorn Creator' && title.isNotEmpty) {
      final parts = title.split(' ');
      if (parts.isNotEmpty && parts[0].length >= 3) {
        final f = parts[0];
        final lf = f.toLowerCase();
        if (lf != 'tikporn' && lf != 'video' && lf != 'sexy' && lf != 'hot' && lf != 'amateur' && lf != 'trending') {
          username = f;
          if (creatorSlug.isEmpty) creatorSlug = lf;
        }
      }
    }

    if (username == 'TikPorn Creator' && raw['group_name'] != null && raw['group_name'].toString().isNotEmpty) {
      username = raw['group_name'].toString();
    }
    if (username == 'TikPorn Creator') {
      username = 'Trending Star';
    }

    if (creatorAvatarRaw.isEmpty && creatorSlug.isNotEmpty) {
      creatorAvatarRaw = 'https://image-cdn.tik.porn/model/$creatorSlug/avatar.jpg';
    }

    final creatorAvatar = proxyMediaUrl(creatorAvatarRaw);

    String? directMp4;
    if (raw['video_url'] != null && raw['video_url'].toString().isNotEmpty) {
      directMp4 = raw['video_url'].toString();
    } else if (raw['direct_video_url'] != null && raw['direct_video_url'].toString().isNotEmpty) {
      directMp4 = raw['direct_video_url'].toString();
    } else if (raw['hls_url'] != null && raw['hls_url'].toString().isNotEmpty) {
      directMp4 = raw['hls_url'].toString();
    } else if (raw['direct_hls_url'] != null && raw['direct_hls_url'].toString().isNotEmpty) {
      directMp4 = raw['direct_hls_url'].toString();
    } else if (raw['source'] is Map && raw['source']['src'] != null) {
      directMp4 = raw['source']['src'].toString();
    } else if (raw['sources'] is List) {
      for (final s in raw['sources']) {
        if (s is Map && s['src'] != null) {
          final sUrl = s['src'].toString();
          if (sUrl.contains('.mp4') || sUrl.contains('.m3u8')) {
            directMp4 = sUrl;
            break;
          }
        }
      }
    }

    final likes = (raw['likes'] as num?)?.toInt() ?? 0;
    final views = (raw['views'] as num?)?.toInt() ?? 0;

    String videoPageUrl = (raw['page_url'] ?? raw['basePath'] ?? '/video/$id').toString();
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
      creatorAvatarUrl: creatorAvatar,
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

    // 2. Direct models fallback with verified avatars from image-cdn.tik.porn
    final defaultModels = [
      TikPornModelItem(
        id: 'reiraqx',
        name: 'Reiraqx',
        avatarUrl: proxyMediaUrl('https://image-cdn.tik.porn/model/reiraqx/avatar.jpg'),
        basePath: '/reiraqx',
        videoCount: 40,
      ),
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

  // ── MIX / INTERLEAVE VIDEOS BY CREATOR (ROUND-ROBIN) ───────────────────────

  List<TikPornVideoItem> mixVideosByCreator(List<TikPornVideoItem> list) {
    if (list.length <= 1) return list;
    final Map<String, List<TikPornVideoItem>> byCreator = {};
    final List<String> creatorOrder = [];

    for (final v in list) {
      final key = v.creatorSlug.isNotEmpty
          ? v.creatorSlug
          : (v.username.isNotEmpty ? v.username : 'creator_${v.id}');
      if (!byCreator.containsKey(key)) {
        byCreator[key] = [];
        creatorOrder.add(key);
      }
      byCreator[key]!.add(v);
    }

    final List<TikPornVideoItem> mixed = [];
    int round = 0;
    bool added = true;

    while (added) {
      added = false;
      for (final key in creatorOrder) {
        final creatorList = byCreator[key]!;
        if (round < creatorList.length) {
          mixed.add(creatorList[round]);
          added = true;
        }
      }
      round++;
    }

    return mixed;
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
      final res = await _client.get(Uri.parse(goUrl)).timeout(const Duration(seconds: 12));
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
            final mixed = mixVideosByCreator(result);
            _catalogCache[cacheKey] = mixed;
            return mixed;
          }
        }
      }
    } catch (_) {}

    // 2. Direct Search / Category fallback
    if (cleanCat != null && cleanCat.isNotEmpty) {
      return await searchVideos(cleanCat, page: page);
    }

    // 3. Fallback: Direct Next.js search.json?s=trending
    try {
      final jsonUrl = '/_next/data/$_buildId/search.json?s=trending&page=$page';
      final jsonStr = await _fetch(jsonUrl, isJson: true);
      if (jsonStr.isNotEmpty) {
        final decoded = json.decode(jsonStr) as Map<String, dynamic>;
        final pageProps = decoded['pageProps'];
        if (pageProps is Map<String, dynamic>) {
          final extracted = _extractVideosFromProps(pageProps);
          for (final item in extracted) {
            if (!result.any((e) => e.id == item.id)) {
              result.add(item);
            }
          }
        }
      }
    } catch (_) {}

    // 4. Fallback: Direct Homepage HTML SSR
    if (result.isEmpty && page == 1) {
      try {
        final homeHtml = await _fetch('/');
        if (homeHtml.isNotEmpty) {
          final nextData = _extractNextData(homeHtml);
          final pageProps = nextData?['props']?['pageProps'];
          if (pageProps is Map<String, dynamic>) {
            final homeVideos = _extractVideosFromProps(pageProps);
            for (final item in homeVideos) {
              if (!result.any((e) => e.id == item.id)) {
                result.add(item);
              }
            }
          }
        }
      } catch (_) {}
    }

    // 5. Fallback: Top Creator profile videos (Reiraqx, Lana Rhoades)
    if (result.isEmpty && page == 1) {
      for (final creatorSlug in ['reiraqx', 'lana-rhoades']) {
        final profData = await fetchModelProfile(creatorSlug, page: 1);
        if (profData != null && profData['videos'] is List) {
          for (final v in profData['videos']) {
            if (v is TikPornVideoItem && !result.any((e) => e.id == v.id)) {
              result.add(v);
            }
          }
        }
        if (result.length >= 20) break;
      }
    }

    final finalResult = mixVideosByCreator(result);
    if (finalResult.isNotEmpty) {
      _catalogCache[cacheKey] = finalResult;
    }
    return finalResult;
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
      final res = await _client.get(Uri.parse(goUrl)).timeout(const Duration(seconds: 12));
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
            final mixed = mixVideosByCreator(result);
            _catalogCache[cacheKey] = mixed;
            return mixed;
          }
        }
      }
    } catch (_) {}

    // 2. Fallback: Direct Next.js search.json
    try {
      final jsonUrl =
          '/_next/data/$_buildId/search.json?s=${Uri.encodeComponent(cleanQuery)}&page=$page';
      final jsonStr = await _fetch(jsonUrl, isJson: true);
      if (jsonStr.isNotEmpty) {
        final decoded = json.decode(jsonStr) as Map<String, dynamic>;
        final pageProps = decoded['pageProps'];
        if (pageProps is Map<String, dynamic>) {
          final extracted = _extractVideosFromProps(pageProps);
          for (final item in extracted) {
            if (!result.any((e) => e.id == item.id)) {
              result.add(item);
            }
          }
        }
      }
    } catch (_) {}

    final finalResult = mixVideosByCreator(result);
    if (finalResult.isNotEmpty) {
      _catalogCache[cacheKey] = finalResult;
    }
    return finalResult;
  }

  // ── MODEL PROFILE & ALL VIDEOS ─────────────────────────────────────────────

  Future<Map<String, dynamic>?> fetchModelProfile(String slug, {int page = 1}) async {
    final cleanSlug = slug.replaceAll('/', '').trim();
    if (cleanSlug.isEmpty) return null;

    // 1. Try Go Server Profile Endpoint (/api/tikporn/profile)
    try {
      final goUrl = '${AppConstants.goBackendUrl}/api/tikporn/profile?slug=$cleanSlug&page=$page';
      final res = await _client.get(Uri.parse(goUrl)).timeout(const Duration(seconds: 12));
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
          if (videos.isNotEmpty) {
            return {
              'profile': profile,
              'videos': videos,
            };
          }
        }
      }
    } catch (_) {}

    // 2. Fallback: Direct Next.js JSON (/_next/data/buildId/{slug}.json)
    try {
      final jsonUrl = '/_next/data/$_buildId/$cleanSlug.json';
      final jsonStr = await _fetch(jsonUrl, isJson: true);
      if (jsonStr.isNotEmpty) {
        final decoded = json.decode(jsonStr) as Map<String, dynamic>;
        final pageProps = decoded['pageProps'];
        if (pageProps is Map<String, dynamic>) {
          final profile = pageProps['profile'] as Map<String, dynamic>? ?? {};
          final videos = _extractVideosFromProps(pageProps);
          if (videos.isNotEmpty) {
            return {
              'profile': profile,
              'videos': videos,
            };
          }
        }
      }
    } catch (_) {}

    // 3. Fallback: Direct profile HTML (https://tik.porn/{slug})
    try {
      final html = await _fetch('/$cleanSlug');
      if (html.isNotEmpty) {
        final nextData = _extractNextData(html);
        final pageProps = nextData?['props']?['pageProps'];
        if (pageProps is Map<String, dynamic>) {
          final profile = pageProps['profile'] as Map<String, dynamic>? ?? {};
          final videos = _extractVideosFromProps(pageProps);
          return {
            'profile': profile,
            'videos': videos,
          };
        }
      }
    } catch (_) {}

    return null;
  }

  // ── SEARCH TRENDS ──────────────────────────────────────────────────────────

  Future<List<String>> fetchSearchTrends() async {
    try {
      final goUrl = '${AppConstants.goBackendUrl}/api/tikporn/trends';
      final res = await _client.get(Uri.parse(goUrl)).timeout(const Duration(seconds: 8));
      if (res.statusCode == 200 && res.body.isNotEmpty) {
        final decoded = json.decode(res.body) as Map<String, dynamic>;
        if (decoded['success'] == true && decoded['trends'] is List) {
          return (decoded['trends'] as List).map((e) => e.toString()).toList();
        }
      }
    } catch (_) {}

    return [
      'Indian',
      'Desi',
      'Trending',
      'Viral',
      'Teen',
      'POV',
      'Amateur',
      'Bikini',
      'Blowjob',
      'Cowgirl',
      'Interracial',
      'Solo',
      'Threesome',
      'Latina',
      'Russian',
      'Anal',
      'Cosplay',
      'Hardcore',
      'Milf',
      'Big Dick',
      'Petite',
    ];
  }

  // ── FAST STREAM RESOLVER ───────────────────────────────────────────────────

  Future<String?> resolveStreamFast(TikPornVideoItem video) async {
    if (video.extractedMp4Url != null &&
        video.extractedMp4Url!.isNotEmpty &&
        (video.extractedMp4Url!.contains('.mp4') || video.extractedMp4Url!.contains('.m3u8'))) {
      return video.extractedMp4Url;
    }

    // 1. Try Go backend universal extraction (/api/extract?url=...)
    try {
      final ext = await BackendExtractorService.extract(video.url);
      if (ext.success && ext.extractedMp4Url != null && ext.extractedMp4Url!.isNotEmpty) {
        return ext.extractedMp4Url;
      }
    } catch (_) {}

    // 2. Fetch video page JSON (/_next/data/buildId/video/{id}.json)
    try {
      final jsonUrl = '/_next/data/$_buildId/video/${video.id}.json';
      final jsonStr = await _fetch(jsonUrl, isJson: true);
      if (jsonStr.isNotEmpty) {
        final decoded = json.decode(jsonStr) as Map<String, dynamic>;
        final pageProps = decoded['pageProps'];
        if (pageProps is Map<String, dynamic>) {
          final firstVideo = pageProps['firstVideo'] ?? pageProps['video'];
          if (firstVideo is Map<String, dynamic>) {
            final parsed = _parseVideoFromJson(firstVideo);
            if (parsed != null && parsed.extractedMp4Url != null && parsed.extractedMp4Url!.isNotEmpty) {
              return parsed.extractedMp4Url;
            }
          }
        }
      }
    } catch (_) {}

    // 3. Fetch video page HTML (https://tik.porn/video/{id})
    try {
      final html = await _fetch('/video/${video.id}');
      if (html.isNotEmpty) {
        final nextData = _extractNextData(html);
        final pageProps = nextData?['props']?['pageProps'];
        if (pageProps is Map<String, dynamic>) {
          final firstVideo = pageProps['firstVideo'] ?? pageProps['video'];
          if (firstVideo is Map<String, dynamic>) {
            final parsed = _parseVideoFromJson(firstVideo);
            if (parsed != null && parsed.extractedMp4Url != null && parsed.extractedMp4Url!.isNotEmpty) {
              return parsed.extractedMp4Url;
            }
          }
        }
      }
    } catch (_) {}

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
    final candidatePlaylist = playlist ?? [video];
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
