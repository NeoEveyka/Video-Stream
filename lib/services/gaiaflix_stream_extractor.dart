import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'backend_extractor_service.dart';

/// Represents a GaiaFlix Playback Server / Provider
class GaiaFlixServer {
  final int id;
  final String name;
  final String badge;
  final String description;
  final bool isDefault;

  const GaiaFlixServer({
    required this.id,
    required this.name,
    required this.badge,
    required this.description,
    this.isDefault = false,
  });
}

/// Result of stream extraction
class GaiaFlixStreamResult {
  final String url;
  final bool isDirectMedia; // true if direct .m3u8 or .mp4
  final int serverId;
  final String serverName;
  final String? quality;
  final Map<String, String>? headers;

  const GaiaFlixStreamResult({
    required this.url,
    required this.isDirectMedia,
    required this.serverId,
    required this.serverName,
    this.quality,
    this.headers,
  });
}

/// Central Streaming Engine for GaiaFlix Direct Stream Resolution & Multi-Server Failover
class GaiaFlixStreamExtractor {
  static final GaiaFlixStreamExtractor instance = GaiaFlixStreamExtractor._internal();
  GaiaFlixStreamExtractor._internal();

  static const String _gaiaflixBase = 'https://gaiaflix.live';
  static const Map<String, String> _requestHeaders = {
    'User-Agent':
        'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36',
    'Referer': 'https://gaiaflix.live/',
    'Origin': 'https://gaiaflix.live',
    'Accept': 'application/json, text/plain, */*',
  };

  /// List of verified high-speed GaiaFlix servers (Direct Native Playback First)
  static const List<GaiaFlixServer> servers = [
    GaiaFlixServer(
      id: 1,
      name: "Server 1 (VidLink Pro Cinema)",
      badge: "VIP Stream • 1080p",
      description: "Ad-free ultra-fast responsive streaming player with auto-play",
      isDefault: true,
    ),
    GaiaFlixServer(
      id: 2,
      name: "Server 2 (VidSrc CC v2)",
      badge: "Full HD Master",
      description: "High-speed master mirror with multi-audio & subtitles",
    ),
    GaiaFlixServer(
      id: 3,
      name: "Server 3 (SuperEmbed Prime)",
      badge: "Adaptive CDN",
      description: "Fast multi-bitrate server with global fallback links",
    ),
    GaiaFlixServer(
      id: 4,
      name: "Server 4 (EmbedWave Multi-Audio)",
      badge: "Multi-Language",
      description: "Worldwide backup mirror with multi-language audio",
    ),
    GaiaFlixServer(
      id: 5,
      name: "Server 5 (2Embed Cinema)",
      badge: "Universal Mirror",
      description: "Universal high-speed streaming backup mirror",
    ),
    GaiaFlixServer(
      id: 6,
      name: "Server 6 (VidSrc VIP Fallback)",
      badge: "Backup VIP",
      description: "Global fallback streaming mirror",
    ),
  ];

  /// Generate the target embed/stream URL for a given server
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
        // VidLink Pro (Fast, modern, zero-ad player)
        return isTv
            ? "https://vidlink.pro/tv/$tmdbId/$s/$ep?autoplay=true"
            : "https://vidlink.pro/movie/$tmdbId?autoplay=true";

      case 2:
        // VidSrc CC v2
        return isTv
            ? "https://vidsrc.cc/v2/embed/tv/$tmdbId/$s/$ep?autoPlay=true"
            : "https://vidsrc.cc/v2/embed/movie/$tmdbId?autoPlay=true";

      case 3:
        // SuperEmbed
        return isTv
            ? "https://multiembed.mov/?video_id=$tmdbId&tmdb=1&s=$s&e=$ep"
            : "https://multiembed.mov/?video_id=$tmdbId&tmdb=1";

      case 4:
        // EmbedWave
        return isTv
            ? "https://embedwave.cc/embed/tv/$tmdbId/$s/$ep"
            : "https://embedwave.cc/embed/movie/$tmdbId";

      case 5:
        // 2Embed
        return isTv
            ? "https://www.2embed.cc/embedtv/$tmdbId&s=$s&e=$ep"
            : "https://www.2embed.cc/embed/$tmdbId";

      case 6:
        // VidSrc.me fallback
        return isTv
            ? "https://vidsrc.me/embed/tv?tmdb=$tmdbId&season=$s&episode=$ep"
            : "https://vidsrc.me/embed/movie?tmdb=$tmdbId";

      default:
        return isTv
            ? "https://vidlink.pro/tv/$tmdbId/$s/$ep?autoplay=true"
            : "https://vidlink.pro/movie/$tmdbId?autoplay=true";
    }
  }

  /// Attempt to extract a 100% direct playable video stream (.m3u8 / .mp4 / .bin)
  /// Prioritizes native playback inside [VideoPlayerScreen].
  /// If direct stream extraction succeeds, returns direct URL with [isDirectMedia = true].
  /// If not, gracefully returns the embed URL for In-App Player with [isDirectMedia = false].
  Future<GaiaFlixStreamResult> resolveStream({
    required int serverId,
    required String mediaType,
    required int tmdbId,
    int? season,
    int? episode,
  }) async {
    final selectedServer = servers.firstWhere(
      (s) => s.id == serverId,
      orElse: () => servers.first,
    );

    // =========================================================================
    // 1. Go Backend Microservice Extraction (Highest Priority - Full Native Playback)
    // =========================================================================
    final gaiaUrl = mediaType == 'tv'
        ? "$_gaiaflixBase/tv/$tmdbId?s=${season ?? 1}&ep=${episode ?? 1}"
        : "$_gaiaflixBase/movie/$tmdbId";

    try {
      final ext = await BackendExtractorService.extract(gaiaUrl).timeout(
        const Duration(seconds: 12),
      );
      if (ext.success && ext.extractedMp4Url != null && ext.extractedMp4Url!.isNotEmpty) {
        final stream = ext.extractedMp4Url!;
        if (_isDirectMediaUrl(stream)) {
          final proxied = BackendExtractorService.getProxiedStreamUrl(stream, referer: 'https://gaiaflix.live/');
          return GaiaFlixStreamResult(
            url: proxied,
            isDirectMedia: true,
            serverId: selectedServer.id,
            serverName: "${selectedServer.name} (Direct Engine)",
            quality: ext.qualities?.keys.firstOrNull ?? "1080p",
            headers: ext.headers ?? {'Referer': 'https://gaiaflix.live/'},
          );
        }
      }
    } catch (e) {
      debugPrint("GaiaFlix Go backend extractor error: $e");
    }

    // =========================================================================
    // 2. Direct Movie/HLS Source Resolution (Aether HLS Master from Origin)
    // =========================================================================
    if (mediaType == 'movie') {
      try {
        final aetherResult = await _resolveGaiaflixMovieSource(tmdbId).timeout(
          const Duration(seconds: 6),
        );
        if (aetherResult != null) {
          return aetherResult;
        }
      } catch (e) {
        debugPrint("GaiaFlix Aether movie source error: $e");
      }
    }

    // =========================================================================
    // 3. Direct Edge Server Resolution (Zen, Flixer, Raven, Aether)
    // =========================================================================
    try {
      final directResult = await _resolveDirectStream(
        requestedServerId: serverId,
        mediaType: mediaType,
        tmdbId: tmdbId,
        season: season,
        episode: episode,
      ).timeout(const Duration(seconds: 5));

      if (directResult != null && directResult.isDirectMedia) {
        return directResult;
      }
    } catch (e) {
      debugPrint("GaiaFlix direct edge stream resolution error: $e");
    }

    // =========================================================================
    // 4. Fallback across all other direct Edge sources (Zen, Flixer, Raven)
    // =========================================================================
    const fallbackEdges = ['edge-7h2', 'edge-4k9', 'edge-7d6'];
    for (final edge in fallbackEdges) {
      try {
        final res = await _resolveDirectEdgeSource(
          sourceKey: edge,
          mediaType: mediaType,
          tmdbId: tmdbId,
          season: season,
          episode: episode,
        ).timeout(const Duration(seconds: 4));

        if (res != null) {
          return res;
        }
      } catch (_) {}
    }

    final embedUrl = getEmbedUrlForServer(
      serverId: serverId,
      mediaType: mediaType,
      tmdbId: tmdbId,
      season: season,
      episode: episode,
    );

    // =========================================================================
    // 5. Try Go backend microservice extraction on fallback embed
    // =========================================================================
    try {
      final ext = await BackendExtractorService.extract(embedUrl).timeout(
        const Duration(seconds: 5),
      );
      if (ext.success && ext.extractedMp4Url != null && ext.extractedMp4Url!.isNotEmpty) {
        final stream = ext.extractedMp4Url!;
        if (_isDirectMediaUrl(stream)) {
          final proxied = BackendExtractorService.getProxiedStreamUrl(stream, referer: 'https://gaiaflix.live/');
          return GaiaFlixStreamResult(
            url: proxied,
            isDirectMedia: true,
            serverId: selectedServer.id,
            serverName: selectedServer.name,
            headers: ext.headers,
          );
        }
      }
    } catch (_) {}

    // =========================================================================
    // 6. Direct client scrape check (for HTML containing raw .m3u8 / .mp4)
    // =========================================================================
    try {
      final clientStream = await _scrapeDirectMedia(embedUrl).timeout(
        const Duration(seconds: 3),
      );
      if (clientStream != null && clientStream.isNotEmpty) {
        final proxied = BackendExtractorService.getProxiedStreamUrl(clientStream, referer: 'https://gaiaflix.live/');
        return GaiaFlixStreamResult(
          url: proxied,
          isDirectMedia: true,
          serverId: selectedServer.id,
          serverName: selectedServer.name,
        );
      }
    } catch (_) {}

    // =========================================================================
    // 7. Graceful In-App Player Web Fallback (Ad-blocked & sandboxed)
    // =========================================================================
    return GaiaFlixStreamResult(
      url: embedUrl,
      isDirectMedia: false,
      serverId: selectedServer.id,
      serverName: selectedServer.name,
    );
  }

  /// Resolves direct stream for the requested server ID
  Future<GaiaFlixStreamResult?> _resolveDirectStream({
    required int requestedServerId,
    required String mediaType,
    required int tmdbId,
    int? season,
    int? episode,
  }) async {
    switch (requestedServerId) {
      case 1:
        // Server 1 -> Zen (edge-4k9)
        return await _resolveDirectEdgeSource(
          sourceKey: 'edge-4k9',
          mediaType: mediaType,
          tmdbId: tmdbId,
          season: season,
          episode: episode,
          targetServerId: 1,
          targetServerName: "Server 1 (Zen Direct MP4)",
        );

      case 2:
        // Server 2 -> Aether HLS (gaiaflix-movie-source)
        if (mediaType == 'movie') {
          final res = await _resolveGaiaflixMovieSource(tmdbId);
          if (res != null) return res;
        }
        return await _resolveDirectEdgeSource(
          sourceKey: 'edge-4k9',
          mediaType: mediaType,
          tmdbId: tmdbId,
          season: season,
          episode: episode,
          targetServerId: 2,
          targetServerName: "Server 2 (Aether HLS Master)",
        );

      case 3:
        // Server 3 -> Flixer (edge-7h2)
        return await _resolveDirectEdgeSource(
          sourceKey: 'edge-7h2',
          mediaType: mediaType,
          tmdbId: tmdbId,
          season: season,
          episode: episode,
          targetServerId: 3,
          targetServerName: "Server 3 (Flixer Adaptive)",
        );

      case 4:
        // Server 4 -> Raven (edge-7d6)
        return await _resolveDirectEdgeSource(
          sourceKey: 'edge-7d6',
          mediaType: mediaType,
          tmdbId: tmdbId,
          season: season,
          episode: episode,
          targetServerId: 4,
          targetServerName: "Server 4 (Raven Mirror)",
        );

      default:
        // Default -> Zen
        return await _resolveDirectEdgeSource(
          sourceKey: 'edge-4k9',
          mediaType: mediaType,
          tmdbId: tmdbId,
          season: season,
          episode: episode,
          targetServerId: 1,
          targetServerName: "Server 1 (Zen Direct MP4)",
        );
    }
  }

  /// Resolves direct stream via GaiaFlix's internal playback-source API
  Future<GaiaFlixStreamResult?> _resolveDirectEdgeSource({
    required String sourceKey,
    required String mediaType,
    required int tmdbId,
    int? season,
    int? episode,
    int targetServerId = 1,
    String targetServerName = "Server 1 (Zen Direct MP4)",
  }) async {
    final params = {
      'source': sourceKey,
      'tmdb_id': tmdbId.toString(),
      'media_type': mediaType,
    };
    if (mediaType == 'tv') {
      params['season'] = (season ?? 1).toString();
      params['episode'] = (episode ?? 1).toString();
    }

    final uri = Uri.parse('$_gaiaflixBase/api/playback-source').replace(queryParameters: params);
    final response = await http.get(uri, headers: _requestHeaders).timeout(const Duration(seconds: 5));

    if (response.statusCode == 200 && response.body.isNotEmpty) {
      final data = jsonDecode(response.body);
      if (data is Map && data['sources'] is List) {
        final sources = data['sources'] as List;
        if (sources.isNotEmpty) {
          // Sort or prioritize 1080p > 720p > Auto > other
          Map? bestSource;
          for (final candidate in sources) {
            if (candidate is! Map) continue;
            final url = candidate['url']?.toString() ?? '';
            if (url.isEmpty || candidate['type'] == 'embed') continue;

            final q = candidate['quality']?.toString().toLowerCase() ?? '';
            if (q.contains('1080p')) {
              bestSource = candidate;
              break;
            } else if (q.contains('720p') && bestSource == null) {
              bestSource = candidate;
            } else {
              bestSource ??= candidate;
            }
          }

          if (bestSource != null) {
            final rawUrl = bestSource['url'].toString();
            final fullUrl = rawUrl.startsWith('http') ? rawUrl : '$_gaiaflixBase$rawUrl';
            final quality = bestSource['quality']?.toString() ?? '1080p';

            // Wrap stream through proxy for smooth, unblocked ExoPlayer playback
            final proxiedUrl = BackendExtractorService.getProxiedStreamUrl(fullUrl, referer: 'https://gaiaflix.live/');

            return GaiaFlixStreamResult(
              url: proxiedUrl,
              isDirectMedia: true,
              serverId: targetServerId,
              serverName: targetServerName,
              quality: quality,
              headers: {
                'Referer': 'https://gaiaflix.live/',
                'User-Agent': _requestHeaders['User-Agent']!,
              },
            );
          }
        }
      }
    }
    return null;
  }

  /// Resolves direct stream via GaiaFlix's internal movie-source HLS API
  Future<GaiaFlixStreamResult?> _resolveGaiaflixMovieSource(int tmdbId) async {
    final uri = Uri.parse('$_gaiaflixBase/api/gaiaflix-movie-source?id=$tmdbId');
    final response = await http.get(uri, headers: _requestHeaders).timeout(const Duration(seconds: 4));

    if (response.statusCode == 200 && response.body.isNotEmpty) {
      final data = jsonDecode(response.body);
      if (data is Map && data['sources'] is List) {
        final sources = data['sources'] as List;
        if (sources.isNotEmpty) {
          final first = sources.first;
          if (first is Map && first['url'] != null) {
            final rawPath = first['url'].toString();

            // Check if there is an embedded base64 token pointing directly to the origin
            String targetStream = '$_gaiaflixBase$rawPath';
            final idMatch = RegExp(r'[?&]id=([A-Za-z0-9_\-]+={0,2})').firstMatch(rawPath);
            if (idMatch != null) {
              final token = idMatch.group(1)!;
              final decoded = _tryDecodeBase64(token);
              if (decoded != null && (decoded.startsWith('http://') || decoded.startsWith('https://'))) {
                targetStream = decoded;
              }
            }

            // Wrap stream through proxy for smooth, unblocked ExoPlayer playback
            final proxiedUrl = BackendExtractorService.getProxiedStreamUrl(targetStream, referer: 'https://gaiaflix.live/');

            return GaiaFlixStreamResult(
              url: proxiedUrl,
              isDirectMedia: true,
              serverId: 2,
              serverName: "Server 2 (Aether HLS Master)",
              quality: first['quality']?.toString() ?? '1080p',
              headers: {
                'Referer': 'https://gaiaflix.live/',
                'User-Agent': _requestHeaders['User-Agent']!,
              },
            );
          }
        }
      }
    }
    return null;
  }

  /// Safely decodes base64 string with URL-safe padding
  String? _tryDecodeBase64(String input) {
    try {
      var normalized = input.replaceAll('-', '+').replaceAll('_', '/');
      while (normalized.length % 4 != 0) {
        normalized += '=';
      }
      return utf8.decode(base64Decode(normalized));
    } catch (_) {
      return null;
    }
  }

  /// Helper to check if a URL is directly playable in native video player
  bool _isDirectMediaUrl(String url) {
    final lower = url.toLowerCase();
    return lower.contains('.m3u8') ||
        lower.contains('.mp4') ||
        lower.contains('.bin') ||
        lower.contains('.mkv') ||
        lower.contains('.webm') ||
        lower.contains('googlevideo.com') ||
        lower.contains('/umbrella/media/') ||
        lower.contains('/proxy?url=') ||
        lower.contains('manifest.mpd');
  }

  /// Fast client-side regex scraper to detect direct video feeds in HTML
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
}
