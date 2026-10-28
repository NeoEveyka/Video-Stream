import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'backend_extractor_service.dart';

/// Server definition for FrameXTV Playback Providers
class FrameXTVServer {
  final int id;
  final String providerKey; // 'royal_champion', 'bowler', 'titan', 'giant', 'executioner', 'backup'
  final String name;
  final String badge;
  final String description;
  final bool isDefault;
  final bool isAvailable;

  const FrameXTVServer({
    required this.id,
    required this.providerKey,
    required this.name,
    required this.badge,
    required this.description,
    this.isDefault = false,
    this.isAvailable = true,
  });
}

/// Audio track extracted from FrameXTV multi-audio sources
class FrameXTVAudioTrack {
  final String label;
  final String language;
  final String url;
  final String? trackId;
  final bool isDefault;

  const FrameXTVAudioTrack({
    required this.label,
    required this.language,
    required this.url,
    this.trackId,
    this.isDefault = false,
  });
}

/// Result of stream resolution (either direct .m3u8/.mp4 for Native Player or Embed URL for In-App Player)
class FrameXTVStreamResult {
  final String url;
  final bool isDirectMedia; // true if playable in native VideoPlayerScreen
  final int serverId;
  final String serverName;
  final String? quality;
  final Map<String, String>? qualities;
  final Map<String, String>? subtitles;
  final Map<String, String>? headers;
  final List<FrameXTVAudioTrack>? audioTracks;

  const FrameXTVStreamResult({
    required this.url,
    required this.isDirectMedia,
    required this.serverId,
    required this.serverName,
    this.quality,
    this.qualities,
    this.subtitles,
    this.headers,
    this.audioTracks,
  });
}

/// In-memory cache entry for resolved streams
class _StreamResolutionCacheEntry {
  final FrameXTVStreamResult result;
  final DateTime expiresAt;

  const _StreamResolutionCacheEntry(this.result, this.expiresAt);

  bool get isExpired => DateTime.now().isAfter(expiresAt);
}

/// Central Streaming Engine for FrameXTV Direct Stream & Multi-Server Resolution
class FrameXTVStreamExtractor {
  static final FrameXTVStreamExtractor instance = FrameXTVStreamExtractor._internal();
  FrameXTVStreamExtractor._internal();

  /// High-speed cache for resolved stream results
  static final Map<String, _StreamResolutionCacheEntry> _streamCache = {};
  static final Map<String, Future<FrameXTVStreamResult>> _inFlightResolutions = {};

  /// Official FrameXTV Go streaming API hosts with multi-region redundancy (fastest online hosts first)
  static const List<String> _apiHosts = [
    'https://api.framextv.cc',
    'https://api.framextv.tech',
    'https://api.framextv.pro',
    'https://api.framextv.xyz',
  ];

  static const Map<String, String> _requestHeaders = {
    'User-Agent':
        'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36',
    'Referer': 'https://framextv.cc/',
    'Origin': 'https://framextv.cc',
    'Accept': 'application/json, text/plain, */*',
  };

  /// List of FrameXTV multi-server providers matching official web architecture
  static const List<FrameXTVServer> servers = [
    FrameXTVServer(
      id: 3,
      providerKey: "titan",
      name: "Titan VII",
      badge: "Fast Direct 1080p MP4",
      description: "Direct high-speed 1080p stream with 0s buffer & instant seek",
      isDefault: true,
      isAvailable: true,
    ),
    FrameXTVServer(
      id: 2,
      providerKey: "bowler",
      name: "Bowler XVIII",
      badge: "FHD • Multi-Lang",
      description: "Full HD stream with adaptive bitrate, multi-audio and subtitles",
      isDefault: false,
      isAvailable: true,
    ),
    FrameXTVServer(
      id: 4,
      providerKey: "giant",
      name: "Giant XI",
      badge: "Multi-Audio Cinema",
      description: "Master cinema mirror with multi-audio track streams",
      isAvailable: true,
    ),
    FrameXTVServer(
      id: 5,
      providerKey: "executioner",
      name: "Executioner I",
      badge: "FHD Mirror",
      description: "High-speed mirror node with redundant CDN routing",
      isAvailable: true,
    ),
    FrameXTVServer(
      id: 1,
      providerKey: "royal_champion",
      name: "Royal Champion I",
      badge: "Official HD",
      description: "Official cloud streaming engine (Auto-fallback to Titan/Bowler if upstream busy)",
      isDefault: false,
      isAvailable: true,
    ),
    FrameXTVServer(
      id: 6,
      providerKey: "backup",
      name: "Backup Universal",
      badge: "Universal Mirror",
      description: "Universal fallback server with adaptive bitrate",
      isAvailable: true,
    ),
    FrameXTVServer(
      id: 7,
      providerKey: "super_barbarian",
      name: "Super Barbarian XVI",
      badge: "4K Ultra HD",
      description: "High-bitrate 4K stream cluster",
      isAvailable: true,
    ),
    FrameXTVServer(
      id: 8,
      providerKey: "root_rider",
      name: "Root Rider I",
      badge: "FHD",
      description: "Backup mirror node",
      isAvailable: true,
    ),
    FrameXTVServer(
      id: 9,
      providerKey: "battle_copter",
      name: "Battle Copter I",
      badge: "FHD",
      description: "Edge server cluster",
      isAvailable: true,
    ),
  ];

  static FrameXTVServer getDefaultServer({String mediaType = 'movie'}) {
    if (mediaType == 'movie') {
      return servers.firstWhere((s) => s.id == 3, orElse: () => servers.first);
    }
    return servers.firstWhere((s) => s.id == 2, orElse: () => servers.first);
  }

  static FrameXTVServer get defaultServer =>
      servers.firstWhere((s) => s.isDefault, orElse: () => servers.first);

  /// Generate the target embed stream URL for a given server
  String getEmbedUrlForServer({
    required int serverId,
    required String mediaType,
    required int tmdbId,
    int? season,
    int? episode,
  }) {
    final s = season ?? 1;
    final ep = episode ?? 1;
    final isTv = mediaType == 'tv';

    switch (serverId) {
      case 1:
        // FrameXTV Official (framextv.cc)
        return isTv
            ? "https://framextv.cc/embed/tv/$tmdbId/$s/$ep"
            : "https://framextv.cc/embed/movie/$tmdbId";

      case 2:
        // FrameXTV XYZ Mirror (framextv.xyz)
        return isTv
            ? "https://framextv.xyz/embed/tv/$tmdbId/$s/$ep"
            : "https://framextv.xyz/embed/movie/$tmdbId";

      case 3:
        // FrameXTV Tech (framextv.tech)
        return isTv
            ? "https://framextv.tech/embed/tv/$tmdbId/$s/$ep"
            : "https://framextv.tech/embed/movie/$tmdbId";

      case 4:
        // VidLink Pro VIP
        return isTv
            ? "https://vidlink.pro/tv/$tmdbId/$s/$ep?autoplay=true"
            : "https://vidlink.pro/movie/$tmdbId?autoplay=true";

      case 5:
        // VidSrc CC v2
        return isTv
            ? "https://vidsrc.cc/v2/embed/tv/$tmdbId/$s/$ep?autoPlay=true"
            : "https://vidsrc.cc/v2/embed/movie/$tmdbId?autoPlay=true";

      case 6:
        // SuperEmbed Prime
        return isTv
            ? "https://multiembed.mov/?video_id=$tmdbId&tmdb=1&s=$s&e=$ep"
            : "https://multiembed.mov/?video_id=$tmdbId&tmdb=1";

      default:
        return isTv
            ? "https://framextv.cc/embed/tv/$tmdbId/$s/$ep"
            : "https://framextv.cc/embed/movie/$tmdbId";
    }
  }

  /// Attempts to resolve a direct video stream (.m3u8 / .mp4) for native [VideoPlayerScreen] playback.
  /// Uses in-memory caching and request deduplication to make video start instant (0ms).
  Future<FrameXTVStreamResult> resolveStream({
    required int serverId,
    required String mediaType,
    required int tmdbId,
    int? season,
    int? episode,
  }) async {
    final s = season ?? 1;
    final ep = episode ?? 1;
    final cacheKey = "${serverId}_${mediaType}_${tmdbId}_${s}_$ep";

    // 1. Instant Cache Hit (0ms return for recent resolutions)
    final cached = _streamCache[cacheKey];
    if (cached != null && !cached.isExpired && cached.result.isDirectMedia) {
      return cached.result;
    }

    // 2. In-Flight Request Deduplication
    if (_inFlightResolutions.containsKey(cacheKey)) {
      return await _inFlightResolutions[cacheKey]!;
    }

    final future = _executeResolveStream(
      serverId: serverId,
      mediaType: mediaType,
      tmdbId: tmdbId,
      season: s,
      episode: ep,
      cacheKey: cacheKey,
    );
    _inFlightResolutions[cacheKey] = future;

    try {
      final res = await future;
      return res;
    } finally {
      _inFlightResolutions.remove(cacheKey);
    }
  }

  Future<FrameXTVStreamResult> _executeResolveStream({
    required int serverId,
    required String mediaType,
    required int tmdbId,
    required int season,
    required int episode,
    required String cacheKey,
  }) async {
    final selectedServer = servers.firstWhere(
      (s) => s.id == serverId,
      orElse: () => getDefaultServer(mediaType: mediaType),
    );
    final isTv = mediaType == 'tv';

    // 1. Primary: Lightning Fast Direct FrameXTV Official API Probe (~300-800ms)
    // Directly queries high-performance cloud nodes with multi-mirror failover
    try {
      final directResult = await _queryDirectStreamApi(
        tmdbId: tmdbId,
        isTv: isTv,
        season: season,
        episode: episode,
        selectedServer: selectedServer,
      );
      if (directResult != null && directResult.isDirectMedia && directResult.url.isNotEmpty) {
        _streamCache[cacheKey] = _StreamResolutionCacheEntry(
          directResult,
          DateTime.now().add(const Duration(minutes: 20)),
        );
        return directResult;
      }
    } catch (e) {
      debugPrint("FrameXTV fast direct API probe note: $e");
    }

    // 2. Secondary Fallback: Go Backend Microservice Extraction (Cloud Failover)
    final providerParam = selectedServer.providerKey.isNotEmpty && selectedServer.providerKey != 'backup'
        ? '&provider=${selectedServer.providerKey}'
        : '';
    final typeParam = isTv ? 'type=tv' : 'type=movie';
    final backendQueryUrl = isTv
        ? 'https://framextv.cc/embed/tv/$tmdbId/$season/$episode?$typeParam$providerParam'
        : 'https://framextv.cc/embed/movie/$tmdbId?$typeParam$providerParam';

    try {
      final ext = await BackendExtractorService.extract(backendQueryUrl).timeout(
        const Duration(milliseconds: 3500),
      );
      if (ext.success && ext.extractedMp4Url != null && ext.extractedMp4Url!.isNotEmpty) {
        final stream = ext.extractedMp4Url!;
        if (_isDirectMediaUrl(stream)) {
          final isWorkerOrProxy = stream.contains('/proxy?url=') || stream.contains('workers.dev');
          final proxied = isWorkerOrProxy
              ? stream
              : BackendExtractorService.getProxiedStreamUrl(stream, referer: 'https://framextv.cc/');

          List<FrameXTVAudioTrack>? audioTracks;
          if (ext.audioTracks != null && ext.audioTracks!.isNotEmpty) {
            audioTracks = ext.audioTracks!.map((at) => FrameXTVAudioTrack(
              label: at.label,
              language: at.language,
              url: at.url,
              trackId: at.trackId,
              isDefault: at.isDefault,
            )).toList();
          }

          final res = FrameXTVStreamResult(
            url: proxied,
            isDirectMedia: true,
            serverId: selectedServer.id,
            serverName: "${selectedServer.name} (Go Engine)",
            quality: ext.qualities?.keys.firstOrNull ?? "1080p",
            qualities: ext.qualities,
            subtitles: ext.subtitles,
            headers: ext.headers ?? const {'Referer': 'https://framextv.cc/'},
            audioTracks: audioTracks,
          );
          _streamCache[cacheKey] = _StreamResolutionCacheEntry(
            res,
            DateTime.now().add(const Duration(minutes: 20)),
          );
          return res;
        }
      }
    } catch (e) {
      debugPrint("FrameXTV Go backend extractor error: $e");
    }

    final embedUrl = getEmbedUrlForServer(
      serverId: serverId,
      mediaType: mediaType,
      tmdbId: tmdbId,
      season: season,
      episode: episode,
    );

    // 3. Client Scrape probe for raw .m3u8 / .mp4 in embed HTML
    try {
      final clientStream = await _scrapeDirectMedia(embedUrl).timeout(
        const Duration(seconds: 2),
      );
      if (clientStream != null && clientStream.isNotEmpty) {
        final proxied = (clientStream.contains('workers.dev') || clientStream.contains('/proxy?url='))
            ? clientStream
            : BackendExtractorService.getProxiedStreamUrl(clientStream, referer: 'https://framextv.cc/');
        final res = FrameXTVStreamResult(
          url: proxied,
          isDirectMedia: true,
          serverId: selectedServer.id,
          serverName: "${selectedServer.name} (HLS Direct)",
        );
        _streamCache[cacheKey] = _StreamResolutionCacheEntry(
          res,
          DateTime.now().add(const Duration(minutes: 20)),
        );
        return res;
      }
    } catch (_) {}

    // 4. Fallback: Return embed URL for In-App Cinema Player
    return FrameXTVStreamResult(
      url: embedUrl,
      isDirectMedia: false,
      serverId: selectedServer.id,
      serverName: selectedServer.name,
    );
  }

  /// Queries FrameXTV official API endpoints with intelligent server fallbacks
  Future<FrameXTVStreamResult?> _queryDirectStreamApi({
    required int tmdbId,
    required bool isTv,
    int? season,
    int? episode,
    required FrameXTVServer selectedServer,
  }) async {
    final s = season ?? 1;
    final ep = episode ?? 1;
    final baseQuery = isTv
        ? 'id=$tmdbId&type=tv&season=$s&episode=$ep'
        : 'id=$tmdbId&type=movie';

    // 1. If user chose a specific provider other than royal_champion, try it first
    if (selectedServer.providerKey.isNotEmpty &&
        selectedServer.providerKey != 'backup' &&
        selectedServer.providerKey != 'royal_champion') {
      final targeted = await _fetchFromApiHosts(
        query: '$baseQuery&provider=${selectedServer.providerKey}',
        serverId: selectedServer.id,
        serverName: selectedServer.name,
      );
      if (targeted != null && targeted.isDirectMedia && targeted.url.isNotEmpty) {
        return targeted;
      }
    }

    // 2. Query universal API without provider filter (checks all active cloud nodes in parallel)
    final universal = await _fetchFromApiHosts(
      query: baseQuery,
      serverId: selectedServer.id,
      serverName: selectedServer.name,
    );
    if (universal != null && universal.isDirectMedia && universal.url.isNotEmpty) {
      return universal;
    }

    // 3. Fallback: Titan VII (1080p MP4 direct stream with instant seek)
    if (selectedServer.providerKey != 'titan') {
      final titanRes = await _fetchFromApiHosts(
        query: '$baseQuery&provider=titan',
        serverId: 3,
        serverName: 'Titan VII (1080p)',
      );
      if (titanRes != null && titanRes.isDirectMedia && titanRes.url.isNotEmpty) {
        return titanRes;
      }
    }

    // 4. Fallback: Bowler XVIII (Citadel Multi-Lang adaptive HLS)
    if (selectedServer.providerKey != 'bowler') {
      final bowlerRes = await _fetchFromApiHosts(
        query: '$baseQuery&provider=bowler',
        serverId: 2,
        serverName: 'Bowler XVIII',
      );
      if (bowlerRes != null && bowlerRes.isDirectMedia && bowlerRes.url.isNotEmpty) {
        return bowlerRes;
      }
    }

    // 5. Fallback: Giant XI (Multi-Audio master stream)
    if (selectedServer.providerKey != 'giant') {
      final giantRes = await _fetchFromApiHosts(
        query: '$baseQuery&provider=giant',
        serverId: 4,
        serverName: 'Giant XI',
      );
      if (giantRes != null && giantRes.isDirectMedia && giantRes.url.isNotEmpty) {
        return giantRes;
      }
    }

    // 6. Fallback: Executioner I (Mirror cluster)
    if (selectedServer.providerKey != 'executioner') {
      final execRes = await _fetchFromApiHosts(
        query: '$baseQuery&provider=executioner',
        serverId: 5,
        serverName: 'Executioner I',
      );
      if (execRes != null && execRes.isDirectMedia && execRes.url.isNotEmpty) {
        return execRes;
      }
    }

    return null;
  }

  /// Internal helper to query multi-region API hosts in order with low timeout
  Future<FrameXTVStreamResult?> _fetchFromApiHosts({
    required String query,
    required int serverId,
    required String serverName,
  }) async {
    for (final host in _apiHosts) {
      try {
        final uri = Uri.parse('$host/api/stream?$query');
        final response = await http
            .get(uri, headers: _requestHeaders)
            .timeout(const Duration(milliseconds: 3000));

        if (response.statusCode == 200 && response.body.isNotEmpty) {
          final data = jsonDecode(response.body);
          if (data is Map && data['success'] == true) {
            final parsed = _parseFrameXTVApiResponse(
              data: data,
              serverId: serverId,
              defaultServerName: serverName,
            );
            if (parsed != null && parsed.isDirectMedia && parsed.url.isNotEmpty) {
              return parsed;
            }
          }
        }
      } catch (_) {
        // Try next redundant mirror host
      }
    }
    return null;
  }

  /// Switch to a specific provider server (e.g. 'titan', 'bowler', 'giant', 'executioner')
  Future<FrameXTVStreamResult?> fetchStreamForProvider({
    required int tmdbId,
    required String providerKey,
    required bool isTv,
    int? season,
    int? episode,
  }) async {
    final s = season ?? 1;
    final ep = episode ?? 1;
    final query = isTv
        ? 'id=$tmdbId&type=tv&season=$s&episode=$ep&provider=$providerKey'
        : 'id=$tmdbId&type=movie&provider=$providerKey';

    // 1. Direct fast query to official API hosts
    final direct = await _fetchFromApiHosts(
      query: query,
      serverId: 0,
      serverName: providerKey,
    );
    if (direct != null && direct.isDirectMedia && direct.url.isNotEmpty) {
      return direct;
    }

    // 2. Secondary Go backend fallback
    try {
      final backendQueryUrl = isTv
          ? 'https://framextv.cc/embed/tv/$tmdbId/$s/$ep?type=tv&provider=$providerKey'
          : 'https://framextv.cc/embed/movie/$tmdbId?type=movie&provider=$providerKey';
      final ext = await BackendExtractorService.extract(backendQueryUrl).timeout(
        const Duration(milliseconds: 3200),
      );
      if (ext.success && ext.extractedMp4Url != null && ext.extractedMp4Url!.isNotEmpty) {
        final stream = ext.extractedMp4Url!;
        if (_isDirectMediaUrl(stream)) {
          final isWorkerOrProxy = stream.contains('/proxy?url=') || stream.contains('workers.dev');
          final proxied = isWorkerOrProxy
              ? stream
              : BackendExtractorService.getProxiedStreamUrl(stream, referer: 'https://framextv.cc/');

          List<FrameXTVAudioTrack>? audioTracks;
          if (ext.audioTracks != null && ext.audioTracks!.isNotEmpty) {
            audioTracks = ext.audioTracks!.map((at) => FrameXTVAudioTrack(
              label: at.label,
              language: at.language,
              url: at.url,
              trackId: at.trackId,
              isDefault: at.isDefault,
            )).toList();
          }

          return FrameXTVStreamResult(
            url: proxied,
            isDirectMedia: true,
            serverId: 0,
            serverName: "$providerKey (Go Engine)",
            quality: ext.qualities?.keys.firstOrNull ?? "1080p",
            qualities: ext.qualities,
            subtitles: ext.subtitles,
            headers: ext.headers ?? const {'Referer': 'https://framextv.cc/'},
            audioTracks: audioTracks,
          );
        }
      }
    } catch (_) {}

    return null;
  }

  static final Map<String, String> _languageDisplayNames = {
    'hindi': 'Hindi (हिन्दी)',
    'hin': 'Hindi (हिन्दी)',
    'hi': 'Hindi (हिन्दी)',
    'english': 'English',
    'eng': 'English',
    'en': 'English',
    'telugu': 'Telugu (తెలుగు)',
    'tel': 'Telugu (తెలుగు)',
    'te': 'Telugu (తెలుగు)',
    'tamil': 'Tamil (தமிழ்)',
    'tam': 'Tamil (தமிழ்)',
    'ta': 'Tamil (தமிழ்)',
    'kannada': 'Kannada (ಕನ್ನಡ)',
    'kan': 'Kannada (ಕನ್ನಡ)',
    'kn': 'Kannada (ಕನ್ನಡ)',
    'malayalam': 'Malayalam (മലയാളം)',
    'mal': 'Malayalam (മലയാളം)',
    'ml': 'Malayalam (മലയാളം)',
    'bengali': 'Bengali (বাংলা)',
    'ben': 'Bengali (বাংলা)',
    'bn': 'Bengali (বাংলা)',
    'marathi': 'Marathi (मराठी)',
    'mar': 'Marathi (मराठी)',
    'mr': 'Marathi (मराठी)',
    'gujarati': 'Gujarati (ગુજરાતી)',
    'guj': 'Gujarati (ગુજરાતી)',
    'gu': 'Gujarati (ગુજરાતી)',
    'punjabi': 'Punjabi (ਪੰਜਾਬੀ)',
    'pan': 'Punjabi (ਪੰਜਾਬੀ)',
    'pa': 'Punjabi (ਪੰਜਾਬੀ)',
    'spanish': 'Spanish (Español)',
    'spa': 'Spanish (Español)',
    'es': 'Spanish (Español)',
    'french': 'French (Français)',
    'fre': 'French (Français)',
    'fr': 'French (Français)',
    'german': 'German (Deutsch)',
    'ger': 'German (Deutsch)',
    'de': 'German (Deutsch)',
    'japanese': 'Japanese (日本語)',
    'jpn': 'Japanese (日本語)',
    'ja': 'Japanese (日本語)',
    'korean': 'Korean (한국어)',
    'kor': 'Korean (한국어)',
    'ko': 'Korean (한국어)',
    'chinese': 'Chinese (中文)',
    'chi': 'Chinese (中文)',
    'zh': 'Chinese (中文)',
    'russian': 'Russian (Русский)',
    'rus': 'Russian (Русский)',
    'ru': 'Russian (Русский)',
  };

  static String formatLanguageName(String raw) {
    final lower = raw.trim().toLowerCase();
    if (_languageDisplayNames.containsKey(lower)) {
      return _languageDisplayNames[lower]!;
    }
    for (final entry in _languageDisplayNames.entries) {
      if (lower == entry.key || lower.contains(entry.key)) {
        return entry.value;
      }
    }
    if (raw.isEmpty) return 'Audio Track';
    return raw[0].toUpperCase() + raw.substring(1);
  }

  /// Parses the official FrameXTV API JSON payload into high quality media stream,
  /// structured resolutions (1080p, 720p, etc.), multi-language audio tracks, and subtitles.
  static FrameXTVStreamResult? _parseFrameXTVApiResponse({
    required Map data,
    required int serverId,
    required String defaultServerName,
  }) {
    if (data['success'] != true || data['sources'] is! List) return null;
    final sourcesList = data['sources'] as List;
    if (sourcesList.isEmpty) return null;

    final Map<String, String> qualities = {};
    final List<FrameXTVAudioTrack> audioTracks = [];
    final List<Map<String, dynamic>> validSources = [];
    final Set<String> seenLangs = {};
    final Set<String> seenQualities = {};

    for (int i = 0; i < sourcesList.length; i++) {
      final src = sourcesList[i];
      if (src is! Map || src['url'] == null) continue;
      final rawUrl = src['url'].toString();
      if (rawUrl.isEmpty) continue;
      final urlLower = rawUrl.toLowerCase();
      // Filter out ads, broken upstream proxies (dragonballzfans 403), and trailer clips for full features
      if (urlLower.contains('bigtits') ||
          urlLower.contains('ad_promo') ||
          urlLower.contains('banner_click') ||
          urlLower.contains('dragonballzfans.xyz') ||
          urlLower.contains('/mov/trailer/') ||
          (urlLower.contains('trailer') && !urlLower.contains('trailer_park'))) {
        continue;
      }

      final server = src['server']?.toString() ?? 'Server ${i + 1}';
      final qualityRaw = src['quality']?.toString() ?? 'Auto';
      final type = (src['type']?.toString() ?? 'HLS').toUpperCase();

      validSources.add({
        'url': rawUrl,
        'server': server,
        'quality': qualityRaw,
        'type': type,
      });

      // 1. Detect language from quality ("720p | Hindi") or server ("Giant (Hindi)")
      String? detectedLang;
      String cleanResolution = qualityRaw;
      if (qualityRaw.contains('|')) {
        final parts = qualityRaw.split('|');
        cleanResolution = parts[0].trim();
        detectedLang = parts[1].trim();
      } else {
        final serverLangMatch = RegExp(
          r'\((English|Hindi|Telugu|Tamil|Kannada|Malayalam|Bengali|Spanish|French|German)\)',
          caseSensitive: false,
        ).firstMatch(server);
        if (serverLangMatch != null) {
          detectedLang = serverLangMatch.group(1);
        }
      }

      // Check for internal audioTracks array (e.g. Giant XI)
      if (src['audioTracks'] is List) {
        final list = src['audioTracks'] as List;
        for (final at in list) {
          if (at is Map) {
            final aLang = (at['language'] ?? at['label'] ?? '').toString();
            final aId = (at['id'] ?? '').toString();
            if (aLang.isNotEmpty) {
              final formattedLang = formatLanguageName(aLang);
              final uniqueKey = "$formattedLang-$aId";
              if (!seenLangs.contains(uniqueKey)) {
                seenLangs.add(uniqueKey);
                audioTracks.add(FrameXTVAudioTrack(
                  label: formattedLang,
                  language: aLang,
                  url: rawUrl,
                  trackId: aId,
                  isDefault: at['default'] == true ||
                      aLang.toLowerCase().contains('hin') ||
                      aLang.toLowerCase().contains('eng'),
                ));
              }
            }
          }
        }
      } else if (detectedLang != null && detectedLang.isNotEmpty) {
        final formattedLang = formatLanguageName(detectedLang);
        if (!seenLangs.contains(formattedLang)) {
          seenLangs.add(formattedLang);
          audioTracks.add(FrameXTVAudioTrack(
            label: "$formattedLang ($cleanResolution)",
            language: detectedLang,
            url: rawUrl,
            isDefault: detectedLang.toLowerCase().contains('hin') ||
                detectedLang.toLowerCase().contains('eng'),
          ));
        }
      }

      // 2. Format clean Resolution keys for Quality Selector
      // Only register real, distinct video resolutions (1080p, 720p, 480p, 360p, 4K).
      // DO NOT add server mirrors (Bravo, Echo, Foxtrot, Worker, VPS) as fake "Auto (HLS)" qualities!
      String? qKey;
      if (cleanResolution.toLowerCase().contains('1080')) {
        qKey = "1080p (Full HD)";
      } else if (cleanResolution.toLowerCase().contains('720')) {
        qKey = "720p (HD)";
      } else if (cleanResolution.toLowerCase().contains('480')) {
        qKey = "480p (SD)";
      } else if (cleanResolution.toLowerCase().contains('360')) {
        qKey = "360p (Data Saver)";
      } else if (cleanResolution.toLowerCase().contains('4k') ||
          cleanResolution.toLowerCase().contains('2160')) {
        qKey = "4K (Ultra HD)";
      } else {
        // Generic "Auto" or "HLS" is an adaptive master playlist, not a distinct resolution option
        qKey = null;
      }

      if (qKey != null) {
        if (detectedLang != null && detectedLang.isNotEmpty) {
          qKey = "$qKey - ${formatLanguageName(detectedLang)}";
        }
        if (!seenQualities.contains(qKey)) {
          seenQualities.add(qKey);
          qualities[qKey] = rawUrl;
        }
      }
    }

    if (validSources.isEmpty) return null;

    // Parse Subtitles
    final Map<String, String> subtitles = {};
    if (data['subtitles'] is List) {
      final subsList = data['subtitles'] as List;
      for (int i = 0; i < subsList.length; i++) {
        final sub = subsList[i];
        if (sub is Map && sub['url'] != null) {
          final subUrl = sub['url'].toString();
          if (subUrl.isEmpty) continue;

          var label = (sub['label'] ?? sub['lang'] ?? 'Sub ${i + 1}').toString();
          label = label.replaceAll('Subtitles • ', '').trim();
          if (subtitles.containsKey(label)) {
            label = "$label (${i + 1})";
          }
          subtitles[label] = subUrl;
        }
      }
    }

    // Pick best primary playback source with intelligent quality & language scoring
    Map<String, dynamic> chosen = validSources.first;
    int bestScore = -999;
    for (final s in validSources) {
      int score = 0;
      final q = (s['quality'] ?? '').toString().toLowerCase();
      final srv = (s['server'] ?? '').toString().toLowerCase();
      final u = (s['url'] ?? '').toString().toLowerCase();

      if (q.contains('1080') || srv.contains('1080')) {
        score += 55;
      } else if (q.contains('720') || srv.contains('720')) {
        score += 40;
      } else if (q.contains('4k') || q.contains('2160')) {
        score += 45;
      } else if (q.contains('480') || srv.contains('480')) {
        score += 20;
      } else if (q.contains('dcloud') || q.contains('ipcloud')) {
        score -= 60;
      }

      if (q.contains('hindi') || srv.contains('hindi')) {
        score += 40;
      } else if (q.contains('english') || srv.contains('english')) {
        score += 30;
      }

      // Titan VII 1080p direct MP4 has highest reliability and 0s seek
      if (srv.contains('titan') || u.contains('films365') || u.contains('xstreamx')) {
        score += 50;
      } else if (srv.contains('citadel') || u.contains('hscow') || u.contains('fcxmb')) {
        score += 45;
      }

      if (score > bestScore) {
        bestScore = score;
        chosen = s;
      }
    }

    return FrameXTVStreamResult(
      url: chosen['url'] as String,
      isDirectMedia: true,
      serverId: serverId,
      serverName: "${chosen['server']} (${chosen['quality']})",
      quality: chosen['quality'] as String,
      qualities: qualities,
      audioTracks: audioTracks.isNotEmpty ? audioTracks : null,
      subtitles: subtitles.isNotEmpty ? subtitles : null,
      headers: const {
        'User-Agent':
            'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36',
        'Referer': 'https://framextv.cc/',
      },
    );
  }

  /// Helper to check if a URL is directly playable in native video player
  bool _isDirectMediaUrl(String url) {
    final lower = url.toLowerCase();
    return lower.contains('.m3u8') ||
        lower.contains('.mp4') ||
        lower.contains('.bin') ||
        lower.contains('.mkv') ||
        lower.contains('.webm') ||
        lower.contains('/proxy?url=') ||
        lower.contains('manifest.mpd') ||
        lower.contains('workers.dev') ||
        lower.contains('films365') ||
        lower.contains('xstreamx') ||
        lower.contains('fcxmb') ||
        lower.contains('hscow') ||
        lower.contains('fastcloud') ||
        lower.contains('rivestream') ||
        lower.contains('herewego24');
  }

  /// Fast client-side regex probe to detect direct video streams in HTML
  Future<String?> _scrapeDirectMedia(String url) async {
    try {
      final res = await http.get(
        Uri.parse(url),
        headers: _requestHeaders,
      ).timeout(const Duration(seconds: 3));

      if (res.statusCode == 200 && res.body.isNotEmpty) {
        final body = res.body;

        // Match .m3u8 pattern
        final m3u8Match = RegExp(r'''https?://[^\s"'<>]+\.m3u8[^\s"'<>]*''').firstMatch(body);
        if (m3u8Match != null) return m3u8Match.group(0);

        // Match .mp4 pattern
        final mp4Match = RegExp(r'''https?://[^\s"'<>]+\.mp4[^\s"'<>]*''').firstMatch(body);
        if (mp4Match != null) return mp4Match.group(0);

        // Match source: "..."
        final srcMatch = RegExp(r'''source\s*:\s*["']([^"']+)["']''').firstMatch(body);
        if (srcMatch != null) {
          final cand = srcMatch.group(1)!;
          if (_isDirectMediaUrl(cand)) return cand;
        }
      }
    } catch (_) {}
    return null;
  }

  /// List of domains/keywords for ad & popup suppression in in-app webview
  static const List<String> adBlockDomains = [
    'popads',
    'adsterra',
    'betway',
    '1xbet',
    'casino',
    'propellerads',
    'onclick',
    'track',
    'doubleclick',
    'googleadservices',
    'adform',
    'trafficjunky',
    'redirect',
    'banner',
    'promo',
    'clickadu',
    'exoclick',
    'juicyads',
    'adcash',
    'revenuehits',
    'syndication',
    'adnxs',
  ];

  /// Check if a request URL is an ad/popup attempt
  static bool isBlockedUrl(String url) {
    final lower = url.toLowerCase();

    // Whitelist core streaming domains
    if (lower.contains('framextv.cc') ||
        lower.contains('framextv.xyz') ||
        lower.contains('framextv.tech') ||
        lower.contains('vidlink.pro') ||
        lower.contains('vidsrc.cc') ||
        lower.contains('multiembed.mov') ||
        lower.contains('google.com/recaptcha') ||
        lower.contains('cloudflare.com')) {
      return false;
    }

    for (final ad in adBlockDomains) {
      if (lower.contains(ad)) return true;
    }
    return false;
  }
}
