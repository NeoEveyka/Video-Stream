import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import '../models/framextv_model.dart';

/// Internal memory cache entry for catalog metadata queries
class _FrameXTVCacheEntry {
  final dynamic data;
  final DateTime expiresAt;

  const _FrameXTVCacheEntry(this.data, this.expiresAt);

  bool get isExpired => DateTime.now().isAfter(expiresAt);
}

/// Central Service for FrameXTV catalog discovery, TMDB metadata & streaming queries
class FrameXTVService {
  static final FrameXTVService instance = FrameXTVService._internal();
  FrameXTVService._internal();

  static const String pluginId = 'in.stream.framextv';
  /// Multi-mirror TMDB base URLs (api.tmdb.org bypasses Indian ISP connection resets)
  static const List<String> _tmdbBaseUrls = [
    'https://api.tmdb.org/3',
    'https://api.themoviedb.org/3',
  ];
  static const String tmdbApiKey = '16f62d38fec24f4e6c2adc9388da20ce';

  static const Map<String, String> _requestHeaders = {
    'User-Agent':
        'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36',
    'Accept': 'application/json',
  };

  /// High-speed in-memory cache for 0ms catalog & metadata queries
  static final Map<String, _FrameXTVCacheEntry> _memoryCache = {};
  static final Map<String, Future<dynamic>> _inFlightRequests = {};

  /// Determine optimal TTL based on query endpoint
  Duration _getOptimalTtl(String endpoint) {
    if (endpoint.contains('/season/')) {
      return const Duration(minutes: 30);
    }
    if (endpoint.startsWith('/movie/') || endpoint.startsWith('/tv/')) {
      return const Duration(minutes: 30);
    }
    if (endpoint.startsWith('/search/')) {
      return const Duration(minutes: 5);
    }
    return const Duration(minutes: 15);
  }

  /// Internal helper to perform authenticated TMDB queries with in-memory caching & deduplication
  Future<dynamic> _tmdbGet(String endpoint, Map<String, String> queryParams, {Duration? ttl}) async {
    final sortedKeys = queryParams.keys.toList()..sort();
    final queryString = sortedKeys.map((k) => '$k=${queryParams[k]}').join('&');
    final cacheKey = '$endpoint?$queryString';

    // 1. Fast Cache Hit (0ms return)
    final cached = _memoryCache[cacheKey];
    if (cached != null && !cached.isExpired) {
      return cached.data;
    }

    // 2. In-Flight Request Deduplication
    if (_inFlightRequests.containsKey(cacheKey)) {
      return await _inFlightRequests[cacheKey]!;
    }

    // 3. Execute Request and record in-flight future
    final future = _executeTmdbGet(endpoint, queryParams, cacheKey, ttl ?? _getOptimalTtl(endpoint));
    _inFlightRequests[cacheKey] = future;

    try {
      final result = await future;
      return result;
    } finally {
      _inFlightRequests.remove(cacheKey);
    }
  }

  Future<dynamic> _executeTmdbGet(
    String endpoint,
    Map<String, String> queryParams,
    String cacheKey,
    Duration ttl,
  ) async {
    final params = Map<String, String>.from(queryParams);
    params['api_key'] = tmdbApiKey;

    Object? lastError;
    for (final baseUrl in _tmdbBaseUrls) {
      try {
        final uri = Uri.parse('$baseUrl$endpoint').replace(queryParameters: params);
        final response = await http
            .get(uri, headers: _requestHeaders)
            .timeout(const Duration(seconds: 8));

        if (response.statusCode == 200) {
          final decoded = jsonDecode(response.body);
          _saveToCache(cacheKey, decoded, ttl);
          return decoded;
        }
      } catch (e) {
        lastError = e;
      }
    }

    // Fallback: If TMDB endpoints blocked, attempt FrameXTV official metadata API
    if (endpoint.startsWith('/movie/') || endpoint.startsWith('/tv/')) {
      final idMatch = RegExp(r'/(?:movie|tv)/(\d+)').firstMatch(endpoint);
      if (idMatch != null) {
        final tmdbId = idMatch.group(1)!;
        try {
          final res = await http.get(
            Uri.parse('https://api.framextv.xyz/api/meta?id=$tmdbId'),
            headers: _requestHeaders,
          ).timeout(const Duration(seconds: 5));
          if (res.statusCode == 200) {
            final d = jsonDecode(res.body);
            if (d['success'] == true) {
              final fallbackData = {
                'id': int.tryParse(tmdbId) ?? 0,
                'title': d['title'],
                'overview': d['category'] ?? '',
                'poster_path': d['poster'],
                'backdrop_path': d['backdrop'],
                'vote_average': 7.5,
              };
              _saveToCache(cacheKey, fallbackData, ttl);
              return fallbackData;
            }
          }
        } catch (_) {}
      }
    }

    throw Exception('TMDB API unreachable: $lastError');
  }

  void _saveToCache(String key, dynamic data, Duration ttl) {
    if (_memoryCache.length >= 400) {
      // Evict expired entries first
      _memoryCache.removeWhere((_, entry) => entry.isExpired);
      // If still too large, prune the oldest 80 entries
      if (_memoryCache.length >= 400) {
        final keysToRemove = _memoryCache.keys.take(80).toList();
        for (final k in keysToRemove) {
          _memoryCache.remove(k);
        }
      }
    }
    _memoryCache[key] = _FrameXTVCacheEntry(data, DateTime.now().add(ttl));
  }

  static String get _todayDateString {
    final now = DateTime.now();
    return "${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}";
  }

  /// 1. Fetch Trending Movies & TV Shows (Weekly or Daily)
  Future<List<FrameXTVItem>> fetchTrending({String timeWindow = 'week', int page = 1}) async {
    try {
      final data = await _tmdbGet('/trending/all/$timeWindow', {
        'page': page.toString(),
        'language': 'en-US',
      });
      final results = data['results'] as List? ?? [];
      final today = _todayDateString;
      return results
          .map((r) => FrameXTVItem.fromJson(r))
          .where((m) {
            if (m.title.isEmpty || m.posterUrl.isEmpty) return false;
            if (m.releaseDate != null && m.releaseDate!.isNotEmpty) {
              if (m.releaseDate!.compareTo(today) > 0) return false;
            }
            return true;
          })
          .toList();
    } catch (e) {
      debugPrint("FrameXTV fetchTrending error: $e");
      return [];
    }
  }

  /// 1a. Fetch ONLY Trending Movies (Released only to guarantee playable streams)
  Future<List<FrameXTVItem>> fetchTrendingMovies({String timeWindow = 'week', int page = 1}) async {
    try {
      final data = await _tmdbGet('/trending/movie/$timeWindow', {
        'page': page.toString(),
        'language': 'en-US',
      });
      final results = data['results'] as List? ?? [];
      final today = _todayDateString;
      return results
          .map((r) => FrameXTVItem.fromJson(r, defaultMediaType: 'movie'))
          .where((m) {
            if (m.title.isEmpty || m.posterUrl.isEmpty) return false;
            if (m.releaseDate != null && m.releaseDate!.isNotEmpty) {
              if (m.releaseDate!.compareTo(today) > 0) return false;
            }
            return true;
          })
          .toList();
    } catch (e) {
      debugPrint("FrameXTV fetchTrendingMovies error: $e");
      return [];
    }
  }

  /// 1b. Fetch ONLY Trending TV Series (Active & Aired only)
  Future<List<FrameXTVItem>> fetchTrendingSeries({String timeWindow = 'week', int page = 1}) async {
    try {
      final data = await _tmdbGet('/trending/tv/$timeWindow', {
        'page': page.toString(),
        'language': 'en-US',
      });
      final results = data['results'] as List? ?? [];
      final today = _todayDateString;
      return results
          .map((r) => FrameXTVItem.fromJson(r, defaultMediaType: 'tv'))
          .where((m) {
            if (m.title.isEmpty || m.posterUrl.isEmpty) return false;
            if (m.releaseDate != null && m.releaseDate!.isNotEmpty) {
              if (m.releaseDate!.compareTo(today) > 0) return false;
            }
            return true;
          })
          .toList();
    } catch (e) {
      debugPrint("FrameXTV fetchTrendingSeries error: $e");
      return [];
    }
  }

  /// 2. Fetch Popular Movies
  Future<List<FrameXTVItem>> fetchPopularMovies({int page = 1}) async {
    try {
      final today = _todayDateString;
      final data = await _tmdbGet('/discover/movie', {
        'page': page.toString(),
        'sort_by': 'popularity.desc',
        'primary_release_date.lte': today,
        'language': 'en-US',
      });
      final results = data['results'] as List? ?? [];
      return results
          .map((r) => FrameXTVItem.fromJson(r, defaultMediaType: 'movie'))
          .where((m) => m.title.isNotEmpty && m.posterUrl.isNotEmpty)
          .toList();
    } catch (e) {
      debugPrint("FrameXTV fetchPopularMovies error: $e");
      return [];
    }
  }

  /// 2b. Fetch Top Rated Movies
  Future<List<FrameXTVItem>> fetchTopRatedMovies({int page = 1}) async {
    try {
      final today = _todayDateString;
      final data = await _tmdbGet('/discover/movie', {
        'page': page.toString(),
        'sort_by': 'vote_average.desc',
        'vote_count.gte': '200',
        'primary_release_date.lte': today,
        'language': 'en-US',
      });
      final results = data['results'] as List? ?? [];
      return results
          .map((r) => FrameXTVItem.fromJson(r, defaultMediaType: 'movie'))
          .where((m) => m.title.isNotEmpty && m.posterUrl.isNotEmpty)
          .toList();
    } catch (e) {
      debugPrint("FrameXTV fetchTopRatedMovies error: $e");
      return [];
    }
  }

  /// 3. Fetch Popular TV Series
  Future<List<FrameXTVItem>> fetchPopularSeries({int page = 1}) async {
    try {
      final data = await _tmdbGet('/tv/popular', {
        'page': page.toString(),
        'language': 'en-US',
      });
      final results = data['results'] as List? ?? [];
      return results.map((r) => FrameXTVItem.fromJson(r, defaultMediaType: 'tv')).toList();
    } catch (e) {
      debugPrint("FrameXTV fetchPopularSeries error: $e");
      return [];
    }
  }

  /// 3b. Fetch Top Rated TV Series
  Future<List<FrameXTVItem>> fetchTopRatedSeries({int page = 1}) async {
    try {
      final data = await _tmdbGet('/tv/top_rated', {
        'page': page.toString(),
        'language': 'en-US',
      });
      final results = data['results'] as List? ?? [];
      return results.map((r) => FrameXTVItem.fromJson(r, defaultMediaType: 'tv')).toList();
    } catch (e) {
      debugPrint("FrameXTV fetchTopRatedSeries error: $e");
      return [];
    }
  }

  /// 4. Fetch Anime & Japanese Animation (Trending / Popular)
  Future<List<FrameXTVItem>> fetchAnime({int page = 1}) async {
    try {
      final data = await _tmdbGet('/discover/tv', {
        'page': page.toString(),
        'with_genres': '16', // Animation
        'with_original_language': 'ja',
        'sort_by': 'popularity.desc',
        'language': 'en-US',
      });
      final results = data['results'] as List? ?? [];
      return results.map((r) => FrameXTVItem.fromJson(r, defaultMediaType: 'tv')).toList();
    } catch (e) {
      debugPrint("FrameXTV fetchAnime error: $e");
      return [];
    }
  }

  /// 4b. Fetch Top Rated Anime Series
  Future<List<FrameXTVItem>> fetchTopRatedAnime({int page = 1}) async {
    try {
      final data = await _tmdbGet('/discover/tv', {
        'page': page.toString(),
        'with_genres': '16',
        'with_original_language': 'ja',
        'sort_by': 'vote_average.desc',
        'vote_count.gte': '60',
        'language': 'en-US',
      });
      final results = data['results'] as List? ?? [];
      return results.map((r) => FrameXTVItem.fromJson(r, defaultMediaType: 'tv')).toList();
    } catch (e) {
      debugPrint("FrameXTV fetchTopRatedAnime error: $e");
      return [];
    }
  }

  /// 4c. Fetch Anime Feature Movies (e.g. Your Name, Suzume, Spirited Away)
  Future<List<FrameXTVItem>> fetchAnimeMovies({int page = 1}) async {
    try {
      final data = await _tmdbGet('/discover/movie', {
        'page': page.toString(),
        'with_genres': '16',
        'with_original_language': 'ja',
        'sort_by': 'popularity.desc',
        'language': 'en-US',
      });
      final results = data['results'] as List? ?? [];
      return results.map((r) => FrameXTVItem.fromJson(r, defaultMediaType: 'movie')).toList();
    } catch (e) {
      debugPrint("FrameXTV fetchAnimeMovies error: $e");
      return [];
    }
  }

  /// 4d. Fetch Anime by Sub-Genre (Action, Fantasy, etc.)
  Future<List<FrameXTVItem>> fetchAnimeBySubGenre({required int genreId, int page = 1}) async {
    try {
      final data = await _tmdbGet('/discover/tv', {
        'page': page.toString(),
        'with_genres': '16,$genreId',
        'with_original_language': 'ja',
        'sort_by': 'popularity.desc',
        'language': 'en-US',
      });
      final results = data['results'] as List? ?? [];
      return results.map((r) => FrameXTVItem.fromJson(r, defaultMediaType: 'tv')).toList();
    } catch (e) {
      debugPrint("FrameXTV fetchAnimeBySubGenre error: $e");
      return [];
    }
  }

  /// 5. Fetch Bollywood & Indian Hindi Movies (Released only)
  Future<List<FrameXTVItem>> fetchHindiMovies({int page = 1}) async {
    try {
      final today = _todayDateString;
      final data = await _tmdbGet('/discover/movie', {
        'page': page.toString(),
        'with_original_language': 'hi',
        'sort_by': 'popularity.desc',
        'primary_release_date.lte': today,
        'language': 'en-US',
      });
      final results = data['results'] as List? ?? [];
      return results
          .map((r) => FrameXTVItem.fromJson(r, defaultMediaType: 'movie'))
          .where((m) => m.title.isNotEmpty && m.posterUrl.isNotEmpty)
          .toList();
    } catch (e) {
      debugPrint("FrameXTV fetchHindiMovies error: $e");
      return [];
    }
  }

  /// 6. Discover by Specific Genre (Action, Sci-Fi, Horror, etc.)
  Future<List<FrameXTVItem>> fetchByGenre({
    required int genreId,
    required String mediaType,
    int page = 1,
  }) async {
    try {
      final endpoint = mediaType == 'tv' ? '/discover/tv' : '/discover/movie';
      final data = await _tmdbGet(endpoint, {
        'page': page.toString(),
        'with_genres': genreId.toString(),
        'sort_by': 'popularity.desc',
        'include_adult': 'false',
        'language': 'en-US',
      });
      final results = data['results'] as List? ?? [];
      return results.map((r) => FrameXTVItem.fromJson(r, defaultMediaType: mediaType)).toList();
    } catch (e) {
      debugPrint("FrameXTV fetchByGenre error: $e");
      return [];
    }
  }

  /// 7. Search Movies and TV Series with keyword
  Future<List<FrameXTVItem>> search({required String query, int page = 1}) async {
    if (query.trim().isEmpty) return [];
    try {
      final data = await _tmdbGet('/search/multi', {
        'query': query.trim(),
        'page': page.toString(),
        'include_adult': 'false',
        'language': 'en-US',
      });
      final results = data['results'] as List? ?? [];
      return results
          .where((r) => r['media_type'] == 'movie' || r['media_type'] == 'tv')
          .map((r) => FrameXTVItem.fromJson(r))
          .toList();
    } catch (e) {
      debugPrint("FrameXTV search error: $e");
      return [];
    }
  }

  /// 7a. Search ONLY Movies
  Future<List<FrameXTVItem>> searchMovies({required String query, int page = 1}) async {
    if (query.trim().isEmpty) return [];
    try {
      final data = await _tmdbGet('/search/movie', {
        'query': query.trim(),
        'page': page.toString(),
        'include_adult': 'false',
        'language': 'en-US',
      });
      final results = data['results'] as List? ?? [];
      return results.map((r) => FrameXTVItem.fromJson(r, defaultMediaType: 'movie')).toList();
    } catch (e) {
      debugPrint("FrameXTV searchMovies error: $e");
      return [];
    }
  }

  /// 7b. Search ONLY TV Series
  Future<List<FrameXTVItem>> searchSeries({required String query, int page = 1}) async {
    if (query.trim().isEmpty) return [];
    try {
      final data = await _tmdbGet('/search/tv', {
        'query': query.trim(),
        'page': page.toString(),
        'include_adult': 'false',
        'language': 'en-US',
      });
      final results = data['results'] as List? ?? [];
      return results.map((r) => FrameXTVItem.fromJson(r, defaultMediaType: 'tv')).toList();
    } catch (e) {
      debugPrint("FrameXTV searchSeries error: $e");
      return [];
    }
  }

  /// 7c. Search Anime (TV series and movies)
  Future<List<FrameXTVItem>> searchAnime({required String query, int page = 1}) async {
    if (query.trim().isEmpty) return [];
    try {
      final data = await _tmdbGet('/search/multi', {
        'query': query.trim(),
        'page': page.toString(),
        'include_adult': 'false',
        'language': 'en-US',
      });
      final results = data['results'] as List? ?? [];
      final animeOnly = results.where((r) {
        if (r['media_type'] != 'movie' && r['media_type'] != 'tv') return false;
        final gIds = (r['genre_ids'] as List?) ?? [];
        final origLang = r['original_language']?.toString().toLowerCase();
        return gIds.contains(16) || origLang == 'ja';
      }).toList();

      if (animeOnly.isNotEmpty) {
        return animeOnly.map((r) => FrameXTVItem.fromJson(r)).toList();
      }

      return results
          .where((r) => r['media_type'] == 'movie' || r['media_type'] == 'tv')
          .map((r) => FrameXTVItem.fromJson(r))
          .toList();
    } catch (e) {
      debugPrint("FrameXTV searchAnime error: $e");
      return [];
    }
  }

  /// 8. Fetch Detailed Metadata for a Movie or Show (with runtime, seasons, credits, recommendations, etc.)
  Future<FrameXTVItem?> fetchItemDetails({required int id, required String mediaType}) async {
    try {
      final endpoint = mediaType == 'tv' ? '/tv/$id' : '/movie/$id';
      final data = await _tmdbGet(endpoint, {
        'language': 'en-US',
        'append_to_response': 'credits,similar,recommendations',
      });
      return FrameXTVItem.fromJson(data, defaultMediaType: mediaType);
    } catch (e) {
      debugPrint("FrameXTV fetchItemDetails error: $e");
      return null;
    }
  }

  /// Fallback: Fetch Cast & Characters if credits not present in details
  Future<List<FrameXTVCastMember>> fetchCast({required int id, required String mediaType}) async {
    try {
      final endpoint = mediaType == 'tv' ? '/tv/$id/credits' : '/movie/$id/credits';
      final data = await _tmdbGet(endpoint, {'language': 'en-US'});
      if (data['cast'] is List) {
        return (data['cast'] as List)
            .take(25)
            .whereType<Map>()
            .map((c) => FrameXTVCastMember.fromJson(Map<String, dynamic>.from(c)))
            .toList();
      }
    } catch (e) {
      debugPrint("FrameXTV fetchCast error: $e");
    }
    return [];
  }

  /// Fallback: Fetch Recommendations / Similar if not present in details
  Future<List<FrameXTVItem>> fetchRecommendations({required int id, required String mediaType}) async {
    final List<FrameXTVItem> items = [];
    final seen = <int>{id};
    for (final sub in ['recommendations', 'similar']) {
      try {
        final endpoint = mediaType == 'tv' ? '/tv/$id/$sub' : '/movie/$id/$sub';
        final data = await _tmdbGet(endpoint, {'language': 'en-US'});
        if (data['results'] is List) {
          for (final r in data['results']) {
            if (r is Map) {
              final item = FrameXTVItem.fromJson(Map<String, dynamic>.from(r), defaultMediaType: mediaType);
              if (item.id > 0 && !seen.contains(item.id)) {
                seen.add(item.id);
                items.add(item);
              }
            }
          }
        }
      } catch (e) {
        debugPrint("FrameXTV fetchRecommendations ($sub) error: $e");
      }
      if (items.length >= 10) break;
    }
    return items;
  }

  /// 9. Fetch Episodes for a specific TV Show Season
  Future<List<FrameXTVEpisode>> fetchSeasonEpisodes({
    required int tvId,
    required int seasonNumber,
  }) async {
    try {
      final data = await _tmdbGet('/tv/$tvId/season/$seasonNumber', {
        'language': 'en-US',
      });
      final episodes = data['episodes'] as List? ?? [];
      return episodes.map((e) => FrameXTVEpisode.fromJson(e, seasonNumber)).toList();
    } catch (e) {
      debugPrint("FrameXTV fetchSeasonEpisodes error: $e");
      return [];
    }
  }
}
