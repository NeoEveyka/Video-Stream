import 'dart:async';
import 'dart:collection';
import 'dart:io';
import 'package:flutter/foundation.dart';

/// Lightweight Background Stream Preloader
/// Warms OS DNS resolution for upcoming stream hosts without opening competing
/// HTTP byte-range downloads that contend with libmpv's C/FFmpeg socket pool.
class StreamPreloaderService {
  static const int _maxEntries = 50;
  static const Duration _entryTtl = Duration(minutes: 5);

  static final LinkedHashMap<String, int> _primedHosts =
      LinkedHashMap<String, int>();

  static void _evictExpired(int nowMs) {
    final cutoff = nowMs - _entryTtl.inMilliseconds;
    _primedHosts.removeWhere((_, timestampMs) => timestampMs < cutoff);
    while (_primedHosts.length >= _maxEntries) {
      _primedHosts.remove(_primedHosts.keys.first);
    }
  }

  /// Warms DNS for [url]'s host so MPV connects without DNS lookup latency.
  static void startPreloading(String url, {Map<String, String>? headers}) {
    if (url.isEmpty || kIsWeb) return;
    final uri = Uri.tryParse(url.trim());
    if (uri == null || !uri.hasScheme || uri.host.isEmpty) return;
    if (uri.scheme != 'http' && uri.scheme != 'https') return;

    final hostKey = uri.host.toLowerCase();
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    _evictExpired(nowMs);

    final existingTs = _primedHosts[hostKey];
    if (existingTs != null &&
        (nowMs - existingTs) < _entryTtl.inMilliseconds) {
      return;
    }

    _primedHosts[hostKey] = nowMs;

    Future.microtask(() async {
      try {
        final lookupFn = debugLookupOverride ?? InternetAddress.lookup;
        await lookupFn(hostKey).timeout(
          const Duration(seconds: 4),
        );
        debugPrint("⚡ StreamPreloader: Warmed DNS for $hostKey");
      } catch (e) {
        debugPrint("StreamPreloader DNS warm notice: $e");
      }
    });
  }

  static void clear() {
    _primedHosts.clear();
  }

  @visibleForTesting
  static Future<List<InternetAddress>> Function(String host)?
      debugLookupOverride;

  @visibleForTesting
  static int get primedHostCount => _primedHosts.length;

  @visibleForTesting
  static bool containsHost(String host) =>
      _primedHosts.containsKey(host.toLowerCase());
}
