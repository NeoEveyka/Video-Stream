import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'cloudflare_db_service.dart';

/// Results of probing a specific CDN mirror
class MirrorProbeResult {
  final String domain;
  final bool isReachable;
  final int latencyMs;
  final int statusCode;

  MirrorProbeResult({
    required this.domain,
    required this.isReachable,
    required this.latencyMs,
    required this.statusCode,
  });
}

/// Intelligent Dynamic Domain Resolver & Self-Healing Engine
/// Exclusively handles HotPic CDN domain rotation & Web Album mirror synchronization
class DomainResolverService {
  static SharedPreferences? _prefs;
  static StreamSubscription? _configSubscription;

  // Global In-Memory Cached State (Instantly available across the entire app)
  static String activeCdnDomain = 'https://cdn3.kiwi99.space';
  static String activeWebDomain = 'https://hotpic2.cc';
  static bool isAutoDiscoveryEnabled = true;
  static DateTime? lastSyncTime;
  static String lastUpdatedBy = 'default';

  static const List<String> knownKiwiCdnHosts = [
    'cdn3.kiwi99.space',
    'videos.kiwi99.space',
    'hotpic2.cc',
    'cdn1.kiwi99.space',
    'cdn2.kiwi99.space',
    'cdn1.kiwi100.space',
    'cdn2.kiwi100.space',
    'cdn1.kiwi101.space',
    'cdn2.kiwi101.space',
    'cdn1.kiwi102.space',
    'cdn2.kiwi102.space',
    'cdn1.kiwi98.space',
    'cdn2.kiwi98.space',
    'cdn1.kiwi103.space',
    'cdn2.kiwi103.space',
    'cdn1.kiwi104.space',
    'cdn2.kiwi104.space',
    'cdn.hotpic1.cc',
    'cdn.hotpic.cc',
    'cdn.hotpic.me',
    'cdn1.hotpic1.cc',
    'hotpic1.cc',
    'hotpic.cc',
  ];

  static const List<String> knownHotPicWebHosts = [
    'hotpic2.cc',
    'hotpic1.cc',
    'hotpic3.cc',
    'hotpic4.cc',
    'hotpic.cc',
    'hotpic.me',
    'hotpic5.cc',
    'hotpic.org',
  ];

  /// Initialize real-time synchronization with Firestore and Local Cache
  static Future<void> initializeHotPicSync() async {
    try {
      _prefs ??= await SharedPreferences.getInstance();

      // 1. Load locally cached values immediately for 0ms startup
      final localCdn = _prefs?.getString('hotpic_active_cdn_domain');
      if (localCdn != null && localCdn.isNotEmpty) {
        activeCdnDomain = _normalizeDomain(localCdn);
      }
      final localWeb = _prefs?.getString('hotpic_active_web_domain');
      if (localWeb != null && localWeb.isNotEmpty) {
        activeWebDomain = _normalizeDomain(localWeb);
      }
      isAutoDiscoveryEnabled = _prefs?.getBool('hotpic_auto_discovery') ?? true;

      // 2. Listen to real-time updates from Firestore (Admin changes or other users' auto-discovery)
      _configSubscription?.cancel();
      _configSubscription = CloudflareDbService.instance.getHotPicCdnConfigStream().listen(
        (data) {
          if (data.isNotEmpty) {
            final cdn = data['activeCdnDomain'] as String?;
            if (cdn != null && cdn.isNotEmpty) {
              activeCdnDomain = _normalizeDomain(cdn);
              _prefs?.setString('hotpic_active_cdn_domain', activeCdnDomain);
            }
            final web = data['activeWebDomain'] as String?;
            if (web != null && web.isNotEmpty) {
              activeWebDomain = _normalizeDomain(web);
              _prefs?.setString('hotpic_active_web_domain', activeWebDomain);
            }
            if (data.containsKey('autoDiscoveryEnabled')) {
              isAutoDiscoveryEnabled = data['autoDiscoveryEnabled'] as bool? ?? true;
              _prefs?.setBool('hotpic_auto_discovery', isAutoDiscoveryEnabled);
            }
            if (data.containsKey('updatedBy')) {
              lastUpdatedBy = data['updatedBy'] as String? ?? 'cloud';
            }
            lastSyncTime = DateTime.now();
            debugPrint("⚡ Synced HotPic CDN Domain from Cloud: $activeCdnDomain");
          }
        },
        onError: (e) {
          debugPrint("HotPic config stream error: $e");
        },
      );
    } catch (e) {
      debugPrint("initializeHotPicSync error: $e");
    }
  }

  /// Ensures URL domain is properly prefixed with https:// and has no trailing slash
  static String _normalizeDomain(String raw) {
    String trimmed = raw.trim();
    if (!trimmed.startsWith('http://') && !trimmed.startsWith('https://')) {
      trimmed = 'https://$trimmed';
    }
    if (trimmed.endsWith('/')) {
      trimmed = trimmed.substring(0, trimmed.length - 1);
    }
    return trimmed;
  }

  /// Strictly checks if a URL belongs to HotPic / Kiwi CDN (/uploads/..., /videos/...) or web album
  static bool isHotPicUrl(String url) {
    if (url.isEmpty) return false;
    final lower = url.toLowerCase();

    // 1. Relative path starting with /uploads/ or /videos/
    if (url.startsWith('/uploads/') || url.startsWith('/videos/')) {
      return true;
    }

    // 2. Kiwi CDN domain or HotPic domain
    if (lower.contains('kiwi') ||
        lower.contains('hotpic') ||
        lower.contains('kiwi99') ||
        lower.contains('kiwi100')) {
      return true;
    }

    // 3. Full CDN URL with uploads/videos and CDN signature
    if ((lower.contains('/uploads/') || lower.contains('/videos/')) &&
        (lower.contains('.space') ||
            lower.contains('.cc') ||
            lower.contains('.me'))) {
      return true;
    }

    return false;
  }

  /// Extracts strictly the relative path `/uploads/YYYY/MM/DD/...` from any HotPic / Kiwi URL
  static String extractHotPicRelativePath(String urlOrPath) {
    if (urlOrPath.isEmpty) return '';
    final int idx = urlOrPath.indexOf('/uploads/');
    if (idx != -1) {
      return urlOrPath.substring(idx);
    }
    final int vidIdx = urlOrPath.indexOf('/videos/');
    if (vidIdx != -1) {
      return urlOrPath.substring(vidIdx);
    }
    if (urlOrPath.startsWith('/')) {
      return urlOrPath;
    }
    return urlOrPath;
  }

  /// Builds a playable full URL using the global active CDN domain and relative path
  static String buildHotPicFullUrl(String urlOrPath, {String? overrideDomain}) {
    if (urlOrPath.isEmpty) return '';

    final rel = extractHotPicRelativePath(urlOrPath);

    // Creator video feeds (/videos/...) are always hosted directly on videos.kiwi99.space
    if (rel.startsWith('/videos/')) {
      return 'https://videos.kiwi99.space$rel';
    }

    // Album uploads (/uploads/...) are hosted on activeCdnDomain (e.g. cdn3.kiwi99.space)
    if (rel.startsWith('/uploads/')) {
      final baseDomain = (overrideDomain != null && overrideDomain.isNotEmpty)
          ? _normalizeDomain(overrideDomain)
          : _normalizeDomain(activeCdnDomain);
      final cleanRel = rel.startsWith('/') ? rel : '/$rel';
      return '$baseDomain$cleanRel';
    }

    // If already a full HTTP(S) URL
    if (urlOrPath.startsWith('http://') || urlOrPath.startsWith('https://')) {
      final lower = urlOrPath.toLowerCase();

      // If hotpic web domain is incorrectly attached to /videos/ or /uploads/, heal to proper CDN
      if (lower.contains('hotpic') && (lower.contains('/videos/') || lower.contains('/uploads/'))) {
        if (lower.contains('/videos/')) {
          final int vIdx = urlOrPath.indexOf('/videos/');
          if (vIdx != -1) return 'https://videos.kiwi99.space${urlOrPath.substring(vIdx)}';
        } else if (lower.contains('/uploads/')) {
          final int uIdx = urlOrPath.indexOf('/uploads/');
          if (uIdx != -1) return '${_normalizeDomain(activeCdnDomain)}${urlOrPath.substring(uIdx)}';
        }
      }

      // If it contains known dead/unresolvable hosts, heal to active CDN domain
      if (lower.contains('kiwi100.') ||
          lower.contains('kiwi101.') ||
          lower.contains('kiwi102.') ||
          lower.contains('cdn1.kiwi99.') ||
          lower.contains('cdn2.kiwi99.')) {
        if (rel.isNotEmpty) {
          final baseDomain = _normalizeDomain(activeCdnDomain);
          final cleanRel = rel.startsWith('/') ? rel : '/$rel';
          return '$baseDomain$cleanRel';
        }
      }
      return urlOrPath;
    }

    // Fallback relative path
    final baseDomain = _normalizeDomain(activeCdnDomain);
    final cleanRel = rel.startsWith('/') ? rel : '/$rel';
    return '$baseDomain$cleanRel';
  }

  /// Builds a CDN-direct thumbnail URL from any HotPic / Kiwi media URL
  static String buildHotPicThumbnailUrl(String mediaUrl) {
    if (mediaUrl.isEmpty) return '';
    final fullUrl = buildHotPicFullUrl(mediaUrl);
    if (fullUrl.contains('/thumb/')) return fullUrl;

    if (fullUrl.contains('/videos/')) {
      final m = RegExp(r'/videos/([^/]+)/([^/]+)\.[a-zA-Z0-9]+', caseSensitive: false).firstMatch(fullUrl);
      if (m != null) {
        return 'https://videos.kiwi99.space/videos/${m.group(1)}/thumb/${m.group(2)}.webp';
      }
    } else if (fullUrl.contains('/uploads/')) {
      final lastSlash = fullUrl.lastIndexOf('/');
      if (lastSlash != -1) {
        final dir = fullUrl.substring(0, lastSlash);
        final file = fullUrl.substring(lastSlash + 1).replaceAll(RegExp(r'\.[a-zA-Z0-9]+$'), '.webp');
        return '$dir/thumb/$file';
      }
    }
    return fullUrl.replaceAll('.mp4', '.webp');
  }

  /// Checks if any URL has domain fallback capability
  static bool hasDomainFallbacks(String url) {
    return isHotPicUrl(url);
  }

  /// Generates ordered candidate URLs for a media URL with alternative active mirror domains
  static List<String> generateMediaCandidates(String rawUrl) {
    if (rawUrl.isEmpty) return [];

    final Set<String> candidates = {};
    final relativePath = extractHotPicRelativePath(rawUrl);

    // 1. Primary candidate: Current active CDN domain
    if (relativePath.isNotEmpty) {
      candidates.add(buildHotPicFullUrl(relativePath));
    } else {
      candidates.add(rawUrl);
    }

    try {
      final uri = Uri.tryParse(rawUrl);
      final host = uri?.host.toLowerCase() ?? '';

      // 2. Numeric variation around current/given host
      final numMatch = RegExp(r'kiwi(\d+)', caseSensitive: false).firstMatch(host);
      if (numMatch != null) {
        final int baseNum = int.tryParse(numMatch.group(1)!) ?? 100;
        for (int delta in [0, 1, 2, 3, -1, -2, 4, 5, -3, 6, 7]) {
          final targetNum = baseNum + delta;
          if (targetNum > 0) {
            final path = relativePath.isNotEmpty ? relativePath : uri?.path ?? '';
            candidates.add('https://cdn1.kiwi$targetNum.space$path');
            candidates.add('https://cdn2.kiwi$targetNum.space$path');
          }
        }
      }

      // 3. Known standard CDN hosts
      for (final targetHost in knownKiwiCdnHosts) {
        final path = relativePath.isNotEmpty ? relativePath : uri?.path ?? '';
        candidates.add('https://$targetHost$path');
      }
    } catch (_) {}

    return candidates.toList();
  }

  /// Generates ordered candidate URLs for Web Album extraction (e.g. hotpic1.cc/album/...)
  static List<String> generateWebAlbumCandidates(String rawUrl) {
    if (rawUrl.isEmpty) return [];

    final Set<String> candidates = {};

    try {
      final uri = Uri.parse(rawUrl);
      final pathAndQuery = uri.hasQuery ? '${uri.path}?${uri.query}' : uri.path;

      // 1. Current active web domain
      candidates.add('$activeWebDomain$pathAndQuery');

      // 2. Known HotPic Web Hosts
      for (final h in knownHotPicWebHosts) {
        candidates.add('https://$h$pathAndQuery');
      }
    } catch (_) {
      candidates.add(rawUrl);
    }

    return candidates.toList();
  }

  /// Fast probe to test if a candidate URL is alive
  static Future<bool> isUrlReachable(String url, {Duration timeout = const Duration(seconds: 3)}) async {
    try {
      final uri = Uri.parse(url);
      final Map<String, String> headers = {
        'User-Agent':
            'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36',
        'Accept': '*/*',
        'Range': 'bytes=0-1024',
      };
      if (isHotPicUrl(url) || url.contains('kiwi') || url.contains('hotpic')) {
        headers['Referer'] = 'https://hotpic2.cc/';
        headers['Origin'] = 'https://hotpic2.cc';
      }

      final response = await http.get(uri, headers: headers).timeout(timeout);

      if (response.statusCode == 200 || response.statusCode == 206) {
        final contentType = response.headers['content-type'] ?? '';
        final lowerType = contentType.toLowerCase();
        if (lowerType.contains('video') ||
            lowerType.contains('octet-stream') ||
            lowerType.contains('image') ||
            lowerType.contains('audio') ||
            lowerType.contains('mpegurl') ||
            lowerType.contains('mp4') ||
            response.bodyBytes.length > 50) {
          return true;
        }
      }
    } catch (_) {}
    return false;
  }

  /// Probes candidate URLs in fast parallel batches to find the first working live media URL
  static Future<String?> findWorkingMediaUrl(String originalUrl, {Duration singleTimeout = const Duration(seconds: 3)}) async {
    final candidates = generateMediaCandidates(originalUrl);
    if (candidates.isEmpty) return null;

    // 1. If current active CDN domain URL is reachable, return it immediately
    if (await isUrlReachable(candidates.first, timeout: singleTimeout)) {
      return candidates.first;
    }

    // 2. Probe candidates in parallel batches of 4
    const int batchSize = 4;
    for (var i = 0; i < candidates.length; i += batchSize) {
      final batch = candidates.sublist(
        i,
        i + batchSize > candidates.length ? candidates.length : i + batchSize,
      );

      final futures = batch.map((url) async {
        final isOk = await isUrlReachable(url, timeout: singleTimeout);
        return isOk ? url : null;
      });

      final results = await Future.wait(futures);
      for (final res in results) {
        if (res != null && res.isNotEmpty) {
          // Instantly save discovered domain and broadcast!
          saveDiscoveredDomain(res, updatedBy: 'auto_discovery');
          debugPrint("✅ Resolved working HotPic CDN domain: $res");
          return res;
        }
      }
    }

    return null;
  }

  /// Saves an active discovered or admin-set domain to memory, SharedPreferences, and Firestore
  static Future<void> saveDiscoveredDomain(
    String discoveredUrlOrHost, {
    String updatedBy = 'auto_discovery',
    String? webDomain,
  }) async {
    try {
      String newCdn = discoveredUrlOrHost.trim();
      final uri = Uri.tryParse(newCdn);
      if (uri != null && uri.host.isNotEmpty) {
        newCdn = '${uri.scheme}://${uri.host}';
      }
      newCdn = _normalizeDomain(newCdn);

      // Check if domain actually changed
      final bool cdnChanged = newCdn != activeCdnDomain;
      final bool webChanged = webDomain != null && _normalizeDomain(webDomain) != activeWebDomain;

      if (cdnChanged) {
        activeCdnDomain = newCdn;
        _prefs?.setString('hotpic_active_cdn_domain', activeCdnDomain);
      }

      if (webChanged) {
        activeWebDomain = _normalizeDomain(webDomain);
        _prefs?.setString('hotpic_active_web_domain', activeWebDomain);
      }

      lastUpdatedBy = updatedBy;
      lastSyncTime = DateTime.now();

      // If domain changed, update in Firestore for all users
      if ((cdnChanged || webChanged) && (isAutoDiscoveryEnabled || updatedBy == 'admin')) {
        debugPrint("🚀 Broadcasting new HotPic CDN domain to all users: $activeCdnDomain ($updatedBy)");
        await CloudflareDbService.instance.updateHotPicCdnConfig(
          activeCdnDomain: activeCdnDomain,
          activeWebDomain: activeWebDomain,
          autoDiscoveryEnabled: isAutoDiscoveryEnabled,
          updatedBy: updatedBy,
        );
      }
    } catch (e) {
      debugPrint("saveDiscoveredDomain error: $e");
    }
  }

  /// Admin Diagnostic Tool: Probes all known CDN mirrors and returns latency & status
  static Future<List<MirrorProbeResult>> probeAllMirrors({
    String samplePath = '/uploads/sample.mp4',
  }) async {
    final List<String> allHosts = [...knownKiwiCdnHosts];
    if (!allHosts.contains(activeCdnDomain.replaceAll('https://', '').replaceAll('http://', ''))) {
      allHosts.insert(0, activeCdnDomain.replaceAll('https://', '').replaceAll('http://', ''));
    }

    final futures = allHosts.map((host) async {
      final targetUrl = 'https://$host';
      final stopwatch = Stopwatch()..start();
      int statusCode = 0;
      bool isOk = false;

      try {
        final uri = Uri.parse(targetUrl);
        final resp = await http.get(
          uri,
          headers: {
            'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36',
            'Referer': 'https://hotpic2.cc/',
          },
        ).timeout(const Duration(seconds: 3));

        stopwatch.stop();
        statusCode = resp.statusCode;
        isOk = resp.statusCode == 200 || resp.statusCode == 206 || resp.statusCode == 301 || resp.statusCode == 302;
      } catch (_) {
        stopwatch.stop();
      }

      return MirrorProbeResult(
        domain: targetUrl,
        isReachable: isOk,
        latencyMs: stopwatch.elapsedMilliseconds,
        statusCode: statusCode,
      );
    });

    final results = await Future.wait(futures);
    results.sort((a, b) {
      if (a.isReachable && !b.isReachable) return -1;
      if (!a.isReachable && b.isReachable) return 1;
      return a.latencyMs.compareTo(b.latencyMs);
    });

    return results;
  }
}
