import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import '../models/vegamovies_model.dart';
import '../utils/constants.dart';
import 'extractors/models/extraction_result.dart';

/// High-Performance Client for the Go Video Extraction & Streaming Microservice
/// Features automatic multi-endpoint failover (USB adb localhost -> PC Wi-Fi IP -> Cloud Render)
class BackendExtractorService {
  static String _activeBaseUrl = AppConstants.renderBackendUrl;

  static String get activeBaseUrl => _activeBaseUrl;

  /// Quick check if Go server is reachable
  static Future<bool> checkHealth() async {
    try {
      final res = await http
          .get(Uri.parse("$_activeBaseUrl/health"))
          .timeout(const Duration(milliseconds: 1800));
      return res.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  /// Ordered list of candidate backend URLs to try
  static List<String> get _candidateUrls {
    return [
      AppConstants.renderBackendUrl,
      if (!kReleaseMode) "http://10.0.2.2:8080",
    ];
  }

  /// Extract playable video stream from original URL using Go Backend (Fast domain router + Universal fallback)
  static Future<ExtractionResult> extract(
    String rawUrl, {
    bool forceRefresh = false,
    Duration? timeout,
  }) async {
    return _extractWithEndpoint(
      rawUrl,
      path: "/api/extract",
      forceRefresh: forceRefresh,
      requestTimeout: timeout,
    );
  }

  /// Extract using Universal Engine directly (for unknown domains or when specific parser is bypassed)
  static Future<ExtractionResult> extractUniversal(
    String rawUrl, {
    bool forceRefresh = false,
    Duration? timeout,
  }) async {
    return _extractWithEndpoint(
      rawUrl,
      path: "/api/universal",
      forceRefresh: forceRefresh,
      requestTimeout: timeout,
    );
  }

  /// Generates the same-host relay URL (/api/pb-stream) for a PimpBunny watch page.
  /// PimpBunny binds its CDN `v-acctoken` to the requesting IP; streaming through
  /// the Go same-host relay ensures the request and extraction share one IP and bypasses 403 blocks.
  static String buildPimpBunnyRelayUrl(String pageUrl, {String? quality}) {
    final cleanPage = pageUrl.trim();
    final payload = <String, dynamic>{
      'p': cleanPage,
      if (quality != null && quality.trim().isNotEmpty) 'q': quality.trim(),
    };
    final jsonStr = jsonEncode(payload);
    final b64 = base64Url.encode(utf8.encode(jsonStr)).replaceAll('=', '');
    return '$_activeBaseUrl/api/pb-stream?u=$b64';
  }

  /// PimpBunny dedicated extractor + same-host relay.
  ///
  /// PimpBunny (KVS engine) mints a `v-acctoken` that is only accepted by the CDN
  /// for the IP that fetched the watch page. A token minted by the Go server can
  /// therefore never be played directly on a device, and a device token can never
  /// be relayed. The server endpoint returns both:
  ///   * `playable_url` - direct CDN URL (works when the device is not blocked)
  ///   * `relay_url`    - `/api/pb-stream` URL the device can always play
  ///
  /// PimpBunny's origin regularly needs 10-40s to render a watch page (and Render
  /// cold starts add another 20-50s), so this call uses a dedicated long timeout
  /// instead of the generic 12s budget that used to abort every cold extraction.
  static Future<ExtractionResult> extractPimpBunnyRelay(
    String rawUrl, {
    bool forceRefresh = false,
    Duration timeout = const Duration(seconds: 75),
  }) async {
    return _extractWithEndpoint(
      rawUrl,
      path: "/api/pimpbunny/extract",
      forceRefresh: forceRefresh,
      requestTimeout: timeout,
    );
  }

  static Future<ExtractionResult> _extractWithEndpoint(
    String rawUrl, {
    required String path,
    bool forceRefresh = false,
    Duration? requestTimeout,
  }) async {
    final cleanUrl = rawUrl.trim();
    if (cleanUrl.isEmpty) {
      return ExtractionResult(
        success: false,
        title: "Invalid URL",
        message: "URL cannot be empty",
      );
    }

    final candidates = _candidateUrls;

    for (final baseUrl in candidates) {
      try {
        final isLocal = baseUrl.contains('localhost') || baseUrl.contains('10.0.2.2') || baseUrl.contains('192.168.');
        final timeoutDuration = isLocal
            ? const Duration(milliseconds: 1200)
            : (requestTimeout ?? const Duration(seconds: 12));

        final endpoint = Uri.parse("$baseUrl$path").replace(queryParameters: {
          'url': cleanUrl,
          if (forceRefresh) 'refresh': 'true',
        });
        http.Response response;
        try {
          response = await http
              .post(
                endpoint,
                headers: {
                  'Content-Type': 'application/json',
                  'Accept': 'application/json',
                },
                body: jsonEncode({
                  'url': cleanUrl,
                  if (forceRefresh) 'refresh': true,
                }),
              )
              .timeout(timeoutDuration);
          // Only retry with GET when the endpoint clearly rejects POST bodies.
          // Retrying after a timeout would double the (already long) wait for
          // slow sites such as PimpBunny.
          if (response.statusCode == 405 ||
              response.statusCode == 415 ||
              response.statusCode == 400 ||
              response.body.contains("Missing target URL")) {
            response = await http
                .get(endpoint, headers: {'Accept': 'application/json'})
                .timeout(timeoutDuration);
          }
        } on TimeoutException {
          rethrow;
        } catch (_) {
          response = await http
              .get(endpoint, headers: {'Accept': 'application/json'})
              .timeout(timeoutDuration);
        }

        if (response.statusCode == 200) {
          final Map<String, dynamic> data = jsonDecode(response.body);
          if (data['success'] == true) {
            _activeBaseUrl = baseUrl; // Cache working base URL!

            String? playableUrl = data['playable_url']?.toString();
            String? thumbUrl = data['thumbnail_url']?.toString();
            final bool needsProxy = data['needs_proxy'] == true;

            if (playableUrl != null && playableUrl.isNotEmpty) {
              playableUrl = sanitizeBackendUrl(playableUrl, _activeBaseUrl);
            }
            if (thumbUrl != null && thumbUrl.isNotEmpty) {
              thumbUrl = sanitizeBackendUrl(thumbUrl, _activeBaseUrl);
            }

            // Automatically convert AV1 video streams to H.264 for universal ExoPlayer compatibility
            if (playableUrl != null && playableUrl.contains('.av1.')) {
              playableUrl = playableUrl.replaceAll('.av1.', '.h264.');
            }

            // If backend indicates stream needs proxy, route through Go proxy endpoint
            if (playableUrl != null && playableUrl.isNotEmpty && needsProxy) {
              playableUrl = getProxiedStreamUrl(playableUrl);
            }

            Map<String, String>? qualities;
            if (data['qualities'] is Map) {
              qualities = (data['qualities'] as Map).map(
                (k, v) {
                  String val = sanitizeBackendUrl(v.toString(), _activeBaseUrl);
                  if (val.contains('.av1.')) {
                    val = val.replaceAll('.av1.', '.h264.');
                  }
                  return MapEntry(k.toString(), needsProxy ? getProxiedStreamUrl(val) : val);
                },
              );
            }

            Map<String, String>? subtitles;
            if (data['subtitles'] is Map) {
              subtitles = (data['subtitles'] as Map).map(
                (k, v) => MapEntry(k.toString(), sanitizeBackendUrl(v.toString(), _activeBaseUrl)),
              );
            }

            Map<String, String>? headers;
            if (data['headers'] is Map) {
              headers = (data['headers'] as Map).map(
                (k, v) => MapEntry(k.toString(), v.toString()),
              );
            }

            // Same-host relay (server-side extract + stream). Needed for CDNs
            // that bind their media token to the requesting IP.
            String? relayUrl = data['relay_url']?.toString();
            if (relayUrl != null && relayUrl.trim().isEmpty) relayUrl = null;
            Map<String, String>? relayQualities;
            if (data['relay_qualities'] is Map) {
              relayQualities = (data['relay_qualities'] as Map).map(
                (k, v) => MapEntry(k.toString(), v.toString()),
              );
            }

            List<VegaSeason>? seasons;
            if (data['seasons'] is List) {
              try {
                seasons = (data['seasons'] as List)
                    .map((s) => VegaSeason.fromJson(Map<String, dynamic>.from(s as Map)))
                    .toList();
              } catch (_) {}
            }

            List<ExtractedAudioTrack>? audioTracks;
            if (data['audio_tracks'] is List) {
              try {
                audioTracks = (data['audio_tracks'] as List).map((at) {
                  final m = Map<String, dynamic>.from(at as Map);
                  final trackUrl = sanitizeBackendUrl(m['url']?.toString() ?? '', _activeBaseUrl);
                  return ExtractedAudioTrack(
                    label: m['label']?.toString() ?? '',
                    language: m['language']?.toString() ?? '',
                    url: needsProxy ? getProxiedStreamUrl(trackUrl) : trackUrl,
                    trackId: m['track_id']?.toString(),
                    isDefault: m['default'] == true,
                  );
                }).toList();
              } catch (_) {}
            }

            return ExtractionResult(
              success: true,
              extractedMp4Url: playableUrl,
              title: data['title']?.toString() ?? '',
              thumbnailUrl: thumbUrl ?? '',
              category: data['category']?.toString() ?? 'Other',
              duration: data['duration']?.toString() ?? '',
              qualities: qualities,
              subtitles: subtitles,
              headers: headers,
              needsProxy: needsProxy,
              seasons: seasons,
              audioTracks: audioTracks,
              relayUrl: relayUrl,
              relayQualities: relayQualities,
              message: data['message']?.toString() ?? "Extracted via Go Engine",
            );
          } else {
            // Backend reached, but site returned no stream
            return ExtractionResult(
              success: false,
              title: data['title']?.toString() ?? '',
              thumbnailUrl: data['thumbnail_url']?.toString() ?? '',
              message: data['message']?.toString() ?? "Could not extract stream",
            );
          }
        }
      } on SocketException catch (_) {
        debugPrint("Go Backend endpoint $baseUrl unreachable, trying next...");
      } on TimeoutException catch (_) {
        debugPrint("Go Backend endpoint $baseUrl timed out, trying next...");
      } catch (e) {
        debugPrint("BackendExtractorService error on $baseUrl: $e");
      }
    }

    return ExtractionResult(
      success: false,
      message: "Could not connect to Go Extraction Engine",
    );
  }

  /// Helper to generate Go Proxy URL for restricted or CORS-blocked streams
  static String getProxiedStreamUrl(String directStreamUrl, {String? referer}) {
    String cleanUrl = directStreamUrl.trim();
    // Prevent recursive proxy URL nesting (unwrap both Go proxy and CF worker proxy)
    while (cleanUrl.contains('/api/proxy?url=') || cleanUrl.contains('/proxy?url=')) {
      try {
        final uri = Uri.parse(cleanUrl);
        final inner = uri.queryParameters['url'];
        if (inner != null && inner.isNotEmpty && inner != cleanUrl) {
          cleanUrl = inner.trim();
        } else {
          break;
        }
      } catch (_) {
        break;
      }
    }
    if (cleanUrl.contains('_TPL_.')) {
      cleanUrl = cleanUrl.replaceAll('_TPL_.', '720p.');
    }
    final lower = cleanUrl.toLowerCase();
    if (lower.contains('phncdn.com') ||
        lower.contains('pornhub.com') ||
        lower.contains('eporner') ||
        lower.contains('indiansexstories') ||
        lower.contains('xvideos') ||
        lower.contains('xhamster') ||
        lower.contains('xhcdn') ||
        lower.contains('xhpingcdn') ||
        lower.contains('xhwide') ||
        lower.contains('spankbang') ||
        lower.contains('gaiaflix') ||
        lower.contains('media.bin') ||
        lower.contains('rousav') ||
        lower.contains('framextv') ||
        lower.contains('dragonballzfans') ||
        lower.contains('fcxmb') ||
        lower.contains('films365') ||
        lower.contains('vdrk.site') ||
        lower.contains('pvtcdn') ||
        lower.contains('desi49') ||
        lower.contains('tnmr.org') ||
        lower.contains('luluvido') ||
        lower.contains('luluvdo') ||
        lower.contains('lulustream') ||
        lower.contains('kiwi') ||
        lower.contains('hotpic') ||
        lower.contains('myd-cdn') ||
        lower.contains('filedownloadlink') ||
        lower.contains('mydesi') ||
        lower.contains('p4455') ||
                lower.contains('hybrows.workers.dev')) {
      String defaultRef = referer ?? '';
      if (defaultRef.isEmpty) {
        if (lower.contains('phncdn.com') || lower.contains('pornhub.com')) {
          defaultRef = 'https://www.pornhub.com/';
        } else if (lower.contains('myd-cdn') || lower.contains('filedownloadlink') || lower.contains('mydesi') || lower.contains('p4455')) {
          defaultRef = 'https://p4455.com/';
        } else if (lower.contains('xhcdn') || lower.contains('xhpingcdn') || lower.contains('xhwide') || lower.contains('xhamster')) {
          defaultRef = 'https://xhwide.com/';
        } else if (lower.contains('pvtcdn') || lower.contains('desi49')) {
          defaultRef = 'https://www.desi49.nl/';
        } else if (lower.contains('tnmr.org') || lower.contains('luluvido') || lower.contains('luluvdo') || lower.contains('lulustream')) {
          defaultRef = 'https://luluvido.com/';
        } else if (lower.contains('eporner')) {
          defaultRef = 'https://www.eporner.com/';
        } else if (lower.contains('gaiaflix') || lower.contains('media.bin') || lower.contains('rousav')) {
          defaultRef = 'https://gaiaflix.live/';
        } else if (lower.contains('kiwi') || lower.contains('hotpic')) {
          defaultRef = 'https://hotpic2.cc/';
        } else if (lower.contains('framextv') ||
            lower.contains('dragonballzfans') ||
            lower.contains('fcxmb') ||
            lower.contains('films365') ||
            lower.contains('vdrk.site') ||
        lower.contains('pvtcdn') ||
        lower.contains('desi49') ||
            lower.contains('hybrows.workers.dev')) {
          defaultRef = 'https://framextv.cc/';
        }
      }
      String cfRes = "${AppConstants.cfWorkerProxyBase}${Uri.encodeComponent(cleanUrl)}";
      if (defaultRef.isNotEmpty) {
        cfRes += "&referer=${Uri.encodeComponent(defaultRef)}";
      }
      return cfRes;
    }

    final effectiveBase = (_activeBaseUrl.contains('localhost') ||
            _activeBaseUrl.contains('127.0.0.1') ||
            _activeBaseUrl.contains('10.0.2.2'))
        ? AppConstants.renderBackendUrl
        : _activeBaseUrl;
    String res = "$effectiveBase/api/proxy?url=${Uri.encodeComponent(cleanUrl)}";
    if (referer != null && referer.isNotEmpty) {
      res += "&referer=${Uri.encodeComponent(referer)}";
    }
    return res;
  }

  /// Rewrites relative paths (e.g. /stream/...) and internal loopback addresses (127.0.0.1:8000)
  /// to the publicly accessible backend domain.
  static String sanitizeBackendUrl(String url, String baseUrl) {
    var clean = url.trim();
    if (clean.isEmpty) return clean;

    final effectiveBase = (baseUrl.contains('localhost') ||
            baseUrl.contains('127.0.0.1') ||
            baseUrl.contains('10.0.2.2'))
        ? AppConstants.renderBackendUrl
        : baseUrl;
    final normalizedBase = effectiveBase.replaceAll(RegExp(r'/+$'), '');

    if (clean.startsWith('/')) {
      return "$normalizedBase$clean";
    }

    if (clean.contains('127.0.0.1') || clean.contains('localhost')) {
      try {
        final uri = Uri.parse(clean);
        final pathWithQuery = "${uri.path}${uri.hasQuery ? '?${uri.query}' : ''}";
        return "$normalizedBase$pathWithQuery";
      } catch (_) {}
    }

    return clean;
  }
}
