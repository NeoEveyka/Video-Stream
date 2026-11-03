import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import '../models/wowmovie_model.dart';
import 'backend_extractor_service.dart';
import 'extractors/models/extraction_result.dart';

/// Service to interact with WowMovie backend endpoints and multi-server video resolvers.
class WowMovieService {
  static const String pluginId = 'in.stream.wowmovie';
  WowMovieService._();
  static final WowMovieService instance = WowMovieService._();

  static const String baseUrl = 'https://www.wowmovie.in';
  static const String tmdbProxyUrl = '$baseUrl/api/tmdb';

  final Map<String, String> _defaultHeaders = const {
    'User-Agent':
        'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36',
    'X-WH-Client': '1',
    'Accept': 'application/json, text/plain, */*',
    'Referer': 'https://www.wowmovie.in/',
  };

  // Simple in-memory cache to prevent repeated rapid fetches
  final Map<String, List<WowMovieItem>> _cache = {};
  final Map<String, WowMovieItem> _detailCache = {};
  final Map<String, List<WowMovieEpisode>> _episodeCache = {};

  // ─── Multi-Server Playback Providers ─────────────────────────────────────
  static final List<WowMovieServer> availableServers = [
    WowMovieServer(
      key: 'ultrashow',
      name: 'UltraShow VIP',
      badge: '1080p Ultra',
      description: 'Ultra fast streaming with multi-audio & subtitles',
      getEmbedUrl: (id, {season = 1, episode = 1, isTv = false}) {
        if (isTv) {
          return 'https://p.ultrashow.club/?tmdb_id=$id&pub=6lukuc9utijc&type=series&season=$season&episode=$episode';
        }
        return 'https://p.ultrashow.club/?tmdb_id=$id&pub=6lukuc9utijc';
      },
    ),
    WowMovieServer(
      key: 'nxsha',
      name: 'NxSha Ultra HD',
      badge: '4K/1080p Fast',
      description: 'Zero buffering high-bitrate CDN streams',
      getEmbedUrl: (id, {season = 1, episode = 1, isTv = false}) {
        if (isTv) {
          return 'https://nxsha.space/embed/tv/$id/$season/$episode';
        }
        return 'https://nxsha.space/embed/movie/$id';
      },
    ),
    WowMovieServer(
      key: 'modiplay',
      name: 'ModiPlay Hindi VIP',
      badge: 'Hindi + Dual',
      description: 'Optimized for Indian content and Hindi dubbed audio',
      getEmbedUrl: (id, {season = 1, episode = 1, isTv = false}) {
        if (isTv) {
          return 'https://rozgarlelo.modiplay.xyz/embed/tmdb/tv?id=$id&s=$season&e=$episode';
        }
        return 'https://rozgarlelo.modiplay.xyz/embed/tmdb/movie?id=$id';
      },
    ),
    WowMovieServer(
      key: 'vidout',
      name: 'VidOut Cloud',
      badge: 'Cloudflare Edge',
      description: 'Global CDN with lowest latency and instant seeking',
      getEmbedUrl: (id, {season = 1, episode = 1, isTv = false}) {
        if (isTv) {
          return 'https://vidout.pages.dev/tv/$id/S$season/E$episode';
        }
        return 'https://vidout.pages.dev/movie/$id';
      },
    ),
    WowMovieServer(
      key: 'fmov',
      name: 'FMov Server',
      badge: 'Auto-Next',
      description: 'Smooth episodic playlist with seamless autoplay',
      getEmbedUrl: (id, {season = 1, episode = 1, isTv = false}) {
        if (isTv) {
          return 'https://fmov.my/embed/series/$id/$season/$episode?autoplay=0&nextEpisode=1';
        }
        return 'https://fmov.my/embed/movie/$id?autoplay=0';
      },
    ),
    WowMovieServer(
      key: 'bingr',
      name: 'Bingr Direct',
      badge: 'Direct Stream',
      description: 'Ad-free clean embedded player experience',
      getEmbedUrl: (id, {season = 1, episode = 1, isTv = false}) {
        if (isTv) {
          return 'https://bingr.one/watch/tv/$id/$season/$episode';
        }
        return 'https://bingr.one/watch/movie/$id';
      },
    ),
    WowMovieServer(
      key: 'vidbolt',
      name: 'VidBolt Mirror',
      badge: 'Multi-Bitrate',
      description: 'Adaptive streaming for 360p, 720p, and 1080p',
      getEmbedUrl: (id, {season = 1, episode = 1, isTv = false}) {
        if (isTv) {
          return 'https://vidbolt.xyz/tv/$id/$season/$episode';
        }
        return 'https://vidbolt.xyz/movie/$id';
      },
    ),
    WowMovieServer(
      key: 'vidrift',
      name: 'VidRift Multi',
      badge: 'Subtitles',
      description: 'Embedded multi-language subtitles and audio tracks',
      getEmbedUrl: (id, {season = 1, episode = 1, isTv = false}) {
        if (isTv) {
          return 'https://embed.vidrift.net/embed/tv/$id/$season/$episode';
        }
        return 'https://embed.vidrift.net/embed/movie/$id';
      },
    ),
  ];

  static WowMovieServer get defaultServer => availableServers.first;

  // ─── TMDB Proxy Fetch Helper ──────────────────────────────────────────────
  Future<dynamic> _fetch(String endpoint, [Map<String, String>? params]) async {
    try {
      final uri = Uri.parse(
        '$tmdbProxyUrl$endpoint',
      ).replace(queryParameters: params);
      final res = await http
          .get(uri, headers: _defaultHeaders)
          .timeout(const Duration(seconds: 12));

      if (res.statusCode == 200) {
        return jsonDecode(res.body);
      }
      debugPrint(
        '[WowMovieService] GET $uri failed with status ${res.statusCode}',
      );
      return null;
    } catch (e) {
      debugPrint('[WowMovieService] Request error for $endpoint: $e');
      return null;
    }
  }

  List<WowMovieItem> _parseItemList(dynamic data, {String? defaultMediaType}) {
    if (data == null) return [];
    final List results = data is Map
        ? (data['results'] as List? ?? [])
        : (data is List ? data : []);
    return results
        .whereType<Map<String, dynamic>>()
        .map(
          (m) => WowMovieItem.fromJson(m, defaultMediaType: defaultMediaType),
        )
        .where((item) => item.posterPath != null && item.posterPath!.isNotEmpty)
        .toList();
  }

  // ─── Category Discovery Methods ───────────────────────────────────────────

  /// Trending Today (Movies & Series combined)
  Future<List<WowMovieItem>> fetchTrending({int page = 1}) async {
    final cacheKey = 'trending_$page';
    if (_cache.containsKey(cacheKey)) return _cache[cacheKey]!;
    final data = await _fetch('/trending/all/day', {'page': '$page'});
    final items = _parseItemList(data);
    if (items.isNotEmpty) _cache[cacheKey] = items;
    return items;
  }

  /// Top 10 / Trending Movies
  Future<List<WowMovieItem>> fetchTop10({int page = 1}) async {
    final cacheKey = 'top10_$page';
    if (_cache.containsKey(cacheKey)) return _cache[cacheKey]!;
    final data = await _fetch('/trending/movie/day', {'page': '$page'});
    final items = _parseItemList(data, defaultMediaType: 'movie');
    if (items.isNotEmpty) _cache[cacheKey] = items;
    return items;
  }

  /// Indian Movies (Bollywood, Hindi Original & Dubbed)
  Future<List<WowMovieItem>> fetchIndianMovies({int page = 1}) async {
    final cacheKey = 'indian_movies_$page';
    if (_cache.containsKey(cacheKey)) return _cache[cacheKey]!;
    final data = await _fetch('/discover/movie', {
      'with_original_language': 'hi',
      'sort_by': 'popularity.desc',
      'page': '$page',
    });
    final items = _parseItemList(data, defaultMediaType: 'movie');
    if (items.isNotEmpty) _cache[cacheKey] = items;
    return items;
  }

  /// Indian Web Series (Hindi TV Shows)
  Future<List<WowMovieItem>> fetchIndianWebseries({int page = 1}) async {
    final cacheKey = 'indian_series_$page';
    if (_cache.containsKey(cacheKey)) return _cache[cacheKey]!;
    final data = await _fetch('/discover/tv', {
      'with_original_language': 'hi',
      'sort_by': 'popularity.desc',
      'page': '$page',
    });
    final items = _parseItemList(data, defaultMediaType: 'tv');
    if (items.isNotEmpty) _cache[cacheKey] = items;
    return items;
  }

  /// Bollywood Blockbusters (Action, Drama, Comedy)
  Future<List<WowMovieItem>> fetchBollywood({int page = 1}) async {
    final cacheKey = 'bollywood_$page';
    if (_cache.containsKey(cacheKey)) return _cache[cacheKey]!;
    final data = await _fetch('/discover/movie', {
      'with_original_language': 'hi',
      'with_genres': '28,18,35',
      'sort_by': 'popularity.desc',
      'page': '$page',
    });
    final items = _parseItemList(data, defaultMediaType: 'movie');
    if (items.isNotEmpty) _cache[cacheKey] = items;
    return items;
  }

  /// South Indian Movies (Telugu, Tamil, Kannada, Malayalam)
  Future<List<WowMovieItem>> fetchSouthIndian({int page = 1}) async {
    final cacheKey = 'south_indian_$page';
    if (_cache.containsKey(cacheKey)) return _cache[cacheKey]!;
    final data = await _fetch('/discover/movie', {
      'with_original_language': 'te|ta|kn|ml',
      'sort_by': 'popularity.desc',
      'page': '$page',
    });
    final items = _parseItemList(data, defaultMediaType: 'movie');
    if (items.isNotEmpty) _cache[cacheKey] = items;
    return items;
  }

  /// Hollywood Movies (English)
  Future<List<WowMovieItem>> fetchHollywood({int page = 1}) async {
    final cacheKey = 'hollywood_$page';
    if (_cache.containsKey(cacheKey)) return _cache[cacheKey]!;
    final data = await _fetch('/discover/movie', {
      'with_original_language': 'en',
      'sort_by': 'popularity.desc',
      'page': '$page',
    });
    final items = _parseItemList(data, defaultMediaType: 'movie');
    if (items.isNotEmpty) _cache[cacheKey] = items;
    return items;
  }

  /// Anime TV Shows
  Future<List<WowMovieItem>> fetchAnime({int page = 1}) async {
    final cacheKey = 'anime_$page';
    if (_cache.containsKey(cacheKey)) return _cache[cacheKey]!;
    final data = await _fetch('/discover/tv', {
      'with_genres': '16',
      'with_original_language': 'ja',
      'sort_by': 'popularity.desc',
      'page': '$page',
    });
    final items = _parseItemList(data, defaultMediaType: 'tv');
    if (items.isNotEmpty) _cache[cacheKey] = items;
    return items;
  }

  /// Top Rated All Time Movies
  Future<List<WowMovieItem>> fetchTopRated({int page = 1}) async {
    final cacheKey = 'top_rated_$page';
    if (_cache.containsKey(cacheKey)) return _cache[cacheKey]!;
    final data = await _fetch('/movie/top_rated', {'page': '$page'});
    final items = _parseItemList(data, defaultMediaType: 'movie');
    if (items.isNotEmpty) _cache[cacheKey] = items;
    return items;
  }

  /// Unified Search (Movies & TV Series)
  Future<List<WowMovieItem>> search(String query, {int page = 1}) async {
    final cleanQ = query.trim();
    if (cleanQ.isEmpty) return [];
    final data = await _fetch('/search/multi', {
      'query': cleanQ,
      'page': '$page',
    });
    return _parseItemList(data);
  }

  /// Detailed Movie or TV info (genres, runtime, seasons count, etc.)
  Future<WowMovieItem?> fetchDetails(int id, {bool isTv = false}) async {
    final cacheKey = '${isTv ? "tv" : "movie"}_$id';
    if (_detailCache.containsKey(cacheKey)) return _detailCache[cacheKey];

    final endpoint = isTv ? '/tv/$id' : '/movie/$id';
    final data = await _fetch(endpoint);
    if (data is Map<String, dynamic>) {
      final item = WowMovieItem.fromJson(
        data,
        defaultMediaType: isTv ? 'tv' : 'movie',
      );
      _detailCache[cacheKey] = item;
      return item;
    }
    return null;
  }

  /// TV Series Episode list for a given season
  Future<List<WowMovieEpisode>> fetchSeasonEpisodes(
    int tvId,
    int seasonNumber,
  ) async {
    final cacheKey = 'episodes_${tvId}_$seasonNumber';
    if (_episodeCache.containsKey(cacheKey)) return _episodeCache[cacheKey]!;

    final data = await _fetch('/tv/$tvId/season/$seasonNumber');
    if (data is Map<String, dynamic> && data['episodes'] is List) {
      final List epList = data['episodes'] as List;
      final episodes = epList
          .whereType<Map<String, dynamic>>()
          .map((e) => WowMovieEpisode.fromJson(e))
          .toList();
      if (episodes.isNotEmpty) {
        _episodeCache[cacheKey] = episodes;
      }
      return episodes;
    }
    return [];
  }

  // ─── Playback Stream Extraction ───────────────────────────────────────────

  /// Resolves the best playable video stream for a given WowMovie item.
  /// 1. Tries Go Backend Extractor with candidate servers to get direct HLS (.m3u8) / MP4 streams.
  /// 2. If direct extraction succeeds, returns direct playable URL with any required headers.
  /// 3. Otherwise returns a high-speed embedded player URL from the selected server.
  Future<ExtractionResult> resolveStream({
    required WowMovieItem item,
    int season = 1,
    int episode = 1,
    String? serverKey,
  }) async {
    final server = availableServers.firstWhere(
      (s) => s.key == serverKey,
      orElse: () => defaultServer,
    );

    final embedUrl = server.getEmbedUrl(
      item.id,
      season: season,
      episode: episode,
      isTv: item.isTv,
    );

    // 1. Try resolving direct stream via Go microservice BackendExtractorService
    try {
      final backendRes = await BackendExtractorService.extract(embedUrl);
      if (backendRes.success &&
          (backendRes.extractedMp4Url?.isNotEmpty ?? false)) {
        return backendRes;
      }
    } catch (e) {
      debugPrint(
        '[WowMovieService] Go microservice extraction fallback note: $e',
      );
    }

    // 2. Also try probing FrameXTV cluster format if available
    try {
      final framexUniversalUrl =
          'https://framextv.cc/embed/${item.isTv ? "tv" : "movie"}/${item.id}${item.isTv ? "/$season/$episode" : ""}';
      final altRes = await BackendExtractorService.extract(framexUniversalUrl);
      if (altRes.success && (altRes.extractedMp4Url?.isNotEmpty ?? false)) {
        return altRes;
      }
    } catch (_) {}

    // 3. Fallback: Return clean embed playback result
    return ExtractionResult(
      success: true,
      extractedMp4Url: embedUrl,
      title: item.isTv
          ? "${item.title} S${season.toString().padLeft(2, '0')}E${episode.toString().padLeft(2, '0')}"
          : item.title,
      thumbnailUrl: item.backdropUrl.isNotEmpty
          ? item.backdropUrl
          : item.posterUrl,
      category: item.isTv ? 'Series' : 'Movies',
      headers: {
        'Referer': baseUrl,
        'User-Agent': _defaultHeaders['User-Agent']!,
      },
      message: "Resolved via ${server.name}",
    );
  }
}
