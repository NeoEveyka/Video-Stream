import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';
import '../models/gaiaflix_model.dart';
import '../models/link_model.dart';
import '../services/plugin_service.dart';

/// Central Service for GaiaFlix Movies, Series, Anime, Cartoons & Live Sports
class GaiaFlixService {
  static final GaiaFlixService instance = GaiaFlixService._internal();
  GaiaFlixService._internal();

  static const String pluginId = 'in.stream.gaiaflix';
  static const String tmdbBaseUrl = 'https://api.themoviedb.org/3';
  static const String tmdbApiKey = '16f62d38fec24f4e6c2adc9388da20ce';
  static const String sportsApiUrl = 'https://bintvjson.lovable.app/api/public/bintvjson';

  static const String vidstuckBaseUrl = 'https://vidstuck.xyz';
  static const String vidnestBaseUrl = 'https://vidnest.fun';
  static const String vidsrcBaseUrl = 'https://vidsrc.cc/v2';

  static const Map<String, String> _requestHeaders = {
    'User-Agent':
        'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36',
    'Accept': 'application/json',
  };

  /// Check whether GaiaFlix plugin is installed in PluginService
  bool isInstalled() {
    return PluginService.instance.installedPlugins
        .any((p) => p.isGaiaFlix && p.isInstalled);
  }

  /// Launch external web page safely in browser
  Future<void> openExternalUrl(String url) async {
    try {
      final uri = Uri.parse(url);
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
      }
    } catch (e) {
      debugPrint("GaiaFlix openExternalUrl error: $e");
    }
  }

  /// Helper for making TMDB API requests
  Future<dynamic> _tmdbGet(String endpoint, Map<String, String> queryParams) async {
    final params = Map<String, String>.from(queryParams);
    params['api_key'] = tmdbApiKey;

    final uri = Uri.parse('$tmdbBaseUrl$endpoint').replace(queryParameters: params);
    final response = await http.get(uri, headers: _requestHeaders).timeout(const Duration(seconds: 12));

    if (response.statusCode == 200) {
      return jsonDecode(response.body);
    } else {
      throw Exception('TMDB API error: ${response.statusCode} - ${response.reasonPhrase}');
    }
  }

  /// 1. Fetch Trending Movies & TV Shows (Weekly)
  Future<List<GaiaFlixItem>> fetchTrending({String timeWindow = 'week', int page = 1}) async {
    try {
      final data = await _tmdbGet('/trending/all/$timeWindow', {
        'page': page.toString(),
        'language': 'en-US',
      });
      final results = data['results'] as List? ?? [];
      return results.map((r) => GaiaFlixItem.fromJson(r)).toList();
    } catch (e) {
      debugPrint("GaiaFlix fetchTrending error: $e");
      return [];
    }
  }

  /// 2. Fetch Movies Catalog
  Future<List<GaiaFlixItem>> fetchMovies({
    int page = 1,
    String sortBy = 'popularity.desc',
    int? genreId,
  }) async {
    try {
      final params = <String, String>{
        'page': page.toString(),
        'sort_by': sortBy,
        'include_adult': 'false',
        'without_genres': '16', // Filter out cartoons/anime
        'language': 'en-US',
      };
      if (genreId != null && genreId > 0) {
        params['with_genres'] = genreId.toString();
      }

      final data = await _tmdbGet('/discover/movie', params);
      final results = data['results'] as List? ?? [];
      return results.map((r) => GaiaFlixItem.fromJson(r, defaultMediaType: 'movie')).toList();
    } catch (e) {
      debugPrint("GaiaFlix fetchMovies error: $e");
      return [];
    }
  }

  /// 2b. Fetch Popular Movies
  Future<List<GaiaFlixItem>> fetchPopularMovies({int page = 1}) async {
    try {
      final data = await _tmdbGet('/movie/popular', {
        'page': page.toString(),
        'language': 'en-US',
      });
      final results = data['results'] as List? ?? [];
      return results.map((r) => GaiaFlixItem.fromJson(r, defaultMediaType: 'movie')).toList();
    } catch (e) {
      debugPrint("GaiaFlix fetchPopularMovies error: $e");
      return [];
    }
  }

  /// 2c. Fetch Top Rated Movies
  Future<List<GaiaFlixItem>> fetchTopRatedMovies({int page = 1}) async {
    try {
      final data = await _tmdbGet('/movie/top_rated', {
        'page': page.toString(),
        'language': 'en-US',
      });
      final results = data['results'] as List? ?? [];
      return results.map((r) => GaiaFlixItem.fromJson(r, defaultMediaType: 'movie')).toList();
    } catch (e) {
      debugPrint("GaiaFlix fetchTopRatedMovies error: $e");
      return [];
    }
  }

  /// 3b. Fetch Popular TV Series
  Future<List<GaiaFlixItem>> fetchPopularSeries({int page = 1}) async {
    try {
      final data = await _tmdbGet('/tv/popular', {
        'page': page.toString(),
        'language': 'en-US',
      });
      final results = data['results'] as List? ?? [];
      return results.map((r) => GaiaFlixItem.fromJson(r, defaultMediaType: 'tv')).toList();
    } catch (e) {
      debugPrint("GaiaFlix fetchPopularSeries error: $e");
      return [];
    }
  }

  /// 3. Fetch Series (TV Shows) Catalog
  Future<List<GaiaFlixItem>> fetchSeries({
    int page = 1,
    String sortBy = 'popularity.desc',
    int? genreId,
  }) async {
    try {
      final params = <String, String>{
        'page': page.toString(),
        'sort_by': sortBy,
        'include_adult': 'false',
        'without_genres': '16', // Filter out anime/cartoons
        'language': 'en-US',
      };
      if (genreId != null && genreId > 0) {
        params['with_genres'] = genreId.toString();
      }

      final data = await _tmdbGet('/discover/tv', params);
      final results = data['results'] as List? ?? [];
      return results.map((r) => GaiaFlixItem.fromJson(r, defaultMediaType: 'tv')).toList();
    } catch (e) {
      debugPrint("GaiaFlix fetchSeries error: $e");
      return [];
    }
  }

  /// 4. Fetch Anime (TV & Movies from Japan with Animation genre 16)
  Future<List<GaiaFlixItem>> fetchAnime({int page = 1, int? genreId}) async {
    try {
      final withGenres = genreId != null ? '16,$genreId' : '16';
      final tvParams = {
        'page': page.toString(),
        'sort_by': 'popularity.desc',
        'include_adult': 'false',
        'with_genres': withGenres,
        'with_original_language': 'ja',
        'language': 'en-US',
      };
      final movieParams = {
        'page': page.toString(),
        'sort_by': 'popularity.desc',
        'include_adult': 'false',
        'with_genres': withGenres,
        'with_original_language': 'ja',
        'language': 'en-US',
      };

      final tvDataFuture = _tmdbGet('/discover/tv', tvParams);
      final movieDataFuture = _tmdbGet('/discover/movie', movieParams);

      final resultsList = await Future.wait([tvDataFuture, movieDataFuture]);
      final tvResults = (resultsList[0]['results'] as List? ?? []).map((r) => GaiaFlixItem.fromJson(r, defaultMediaType: 'tv'));
      final movieResults = (resultsList[1]['results'] as List? ?? []).map((r) => GaiaFlixItem.fromJson(r, defaultMediaType: 'movie'));

      final combined = <GaiaFlixItem>[];
      final maxLen = tvResults.length > movieResults.length ? tvResults.length : movieResults.length;
      final tvList = tvResults.toList();
      final movieList = movieResults.toList();

      for (int i = 0; i < maxLen; i++) {
        if (i < tvList.length) combined.add(tvList[i]);
        if (i < movieList.length) combined.add(movieList[i]);
      }
      return combined;
    } catch (e) {
      debugPrint("GaiaFlix fetchAnime error: $e");
      return [];
    }
  }

  /// 5. Fetch Cartoons (Animation genre 16 with English original language)
  Future<List<GaiaFlixItem>> fetchCartoons({int page = 1, int? genreId}) async {
    try {
      final withGenres = genreId != null ? '16,$genreId' : '16';
      final tvParams = {
        'page': page.toString(),
        'sort_by': 'popularity.desc',
        'include_adult': 'false',
        'with_genres': withGenres,
        'with_original_language': 'en',
        'language': 'en-US',
      };

      final data = await _tmdbGet('/discover/tv', tvParams);
      final results = data['results'] as List? ?? [];
      return results.map((r) => GaiaFlixItem.fromJson(r, defaultMediaType: 'tv')).toList();
    } catch (e) {
      debugPrint("GaiaFlix fetchCartoons error: $e");
      return [];
    }
  }

  /// 6. Global Multi-Search
  Future<List<GaiaFlixItem>> searchCatalog(
    String query, {
    int page = 1,
    String mediaType = 'all',
  }) async {
    if (query.trim().isEmpty) return [];
    try {
      if (mediaType == 'movie') {
        final data = await _tmdbGet('/search/movie', {
          'query': query,
          'page': page.toString(),
          'language': 'en-US',
          'include_adult': 'false',
        });
        final results = data['results'] as List? ?? [];
        return results.map((r) => GaiaFlixItem.fromJson(r, defaultMediaType: 'movie')).toList();
      } else if (mediaType == 'tv') {
        final data = await _tmdbGet('/search/tv', {
          'query': query,
          'page': page.toString(),
          'language': 'en-US',
          'include_adult': 'false',
        });
        final results = data['results'] as List? ?? [];
        return results.map((r) => GaiaFlixItem.fromJson(r, defaultMediaType: 'tv')).toList();
      } else {
        final data = await _tmdbGet('/search/multi', {
          'query': query,
          'page': page.toString(),
          'language': 'en-US',
          'include_adult': 'false',
        });
        final results = data['results'] as List? ?? [];
        return results
            .where((r) => r['media_type'] == 'movie' || r['media_type'] == 'tv')
            .map((r) => GaiaFlixItem.fromJson(r))
            .toList();
      }
    } catch (e) {
      debugPrint("GaiaFlix searchCatalog error: $e");
      return [];
    }
  }

  /// 7. Detailed Media Metadata
  Future<GaiaFlixDetail?> fetchItemDetail(int id, String mediaType) async {
    try {
      final data = await _tmdbGet('/$mediaType/$id', {
        'language': 'en-US',
        'append_to_response': 'credits,images,release_dates,recommendations',
      });
      return GaiaFlixDetail.fromJson(data, mediaType);
    } catch (e) {
      debugPrint("GaiaFlix fetchItemDetail error: $e");
      return null;
    }
  }

  /// 8. Fetch TV Season Episodes
  Future<List<GaiaFlixEpisode>> fetchSeasonEpisodes(int tvId, int seasonNumber) async {
    try {
      final data = await _tmdbGet('/tv/$tvId/season/$seasonNumber', {
        'language': 'en-US',
      });
      final episodes = data['episodes'] as List? ?? [];
      return episodes.map((e) => GaiaFlixEpisode.fromJson(e)).toList();
    } catch (e) {
      debugPrint("GaiaFlix fetchSeasonEpisodes error: $e");
      return [];
    }
  }

  /// 9. Fetch Live Sports Events & Channels from BinTV
  Future<Map<String, List<GaiaFlixSportsEvent>>> fetchSportsCatalog() async {
    try {
      final uri = Uri.parse(sportsApiUrl);
      final response = await http.get(uri, headers: _requestHeaders).timeout(const Duration(seconds: 15));
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        if (data != null && data['success'] == true) {
          final liveList = (data['Live Events'] as List? ?? [])
              .map((e) => GaiaFlixSportsEvent.fromJson(e, fallbackStatus: 'live'))
              .where((e) => e.sources.isNotEmpty)
              .toList();

          final upcomingList = (data['Upcoming Events'] as List? ?? [])
              .map((e) => GaiaFlixSportsEvent.fromJson(e, fallbackStatus: 'upcoming'))
              .where((e) => e.sources.isNotEmpty)
              .toList();

          final channelsList = (data['24/7 Channels'] as List? ?? [])
              .map((e) => GaiaFlixSportsEvent.fromJson(e, fallbackStatus: '24/7'))
              .where((e) => e.sources.isNotEmpty)
              .toList();

          return {
            'live': liveList,
            'upcoming': upcomingList,
            'channels': channelsList,
          };
        }
      }
    } catch (e) {
      debugPrint("GaiaFlix fetchSportsCatalog error: $e");
    }
    return {'live': [], 'upcoming': [], 'channels': []};
  }

  /// 10. Generate Stream Embed & Playable URLs for Server Selection
  String getStreamUrl({
    required String mediaType,
    required int id,
    int? season,
    int? episode,
    int server = 1,
  }) {
    final s = season ?? 1;
    final ep = episode ?? 1;

    switch (server) {
      case 1:
        // Server 1 (Vidstuck - Default Primary GaiaFlix Server)
        if (mediaType == 'tv') {
          return '$vidstuckBaseUrl/embed/tv/$id/$s/$ep?color=e50914&autoplay=false';
        } else {
          return '$vidstuckBaseUrl/embed/movie/$id?color=e50914&autoplay=false';
        }

      case 2:
        // Server 2 (Vidnest Multi-Source)
        if (mediaType == 'tv') {
          return '$vidnestBaseUrl/tv/$id/$s/$ep?prevepisode=hide&nextepisode=hide';
        } else {
          return '$vidnestBaseUrl/movie/$id';
        }

      case 3:
        // Server 3 (VidSrc Alternative Fast Stream)
        if (mediaType == 'tv') {
          return '$vidsrcBaseUrl/embed/tv/$id/$s/$ep';
        } else {
          return '$vidsrcBaseUrl/embed/movie/$id';
        }

      default:
        return '$vidstuckBaseUrl/embed/$mediaType/$id';
    }
  }

  /// Create a LinkModel for in-app video player or library bookmarking
  LinkModel createLinkModel({
    required String id,
    required String title,
    required String description,
    required String streamUrl,
    required String posterUrl,
    String category = 'GaiaFlix',
  }) {
    return LinkModel(
      id: 'gaia_$id',
      userId: 'gaiaflix_user',
      userName: 'GaiaFlix Stream',
      userAvatar: 'https://gaiaflix.live/assets/gaiaflix-favicon.png',
      title: title,
      description: description,
      originalUrl: streamUrl,
      extractedMp4Url: streamUrl,
      thumbnailUrl: posterUrl,
      category: category,
      createdAt: DateTime.now(),
    );
  }
}
