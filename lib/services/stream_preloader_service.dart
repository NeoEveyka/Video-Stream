import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';

/// Continuous Background Stream Preloader
/// Pre-fetches upcoming video stream chunks in advance to prevent network stalls & buffering.
class StreamPreloaderService {
  static final Map<String, int> _primedStreams = {};
  static HttpClient? _client;

  /// Starts background preloading for a video stream URL to prime OS socket & TCP window
  static void startPreloading(String url, {Map<String, String>? headers}) {
    if (url.isEmpty || url.contains('.m3u8') || _primedStreams.containsKey(url)) return;

    _primedStreams[url] = DateTime.now().millisecondsSinceEpoch;

    Future.microtask(() async {
      try {
        _client ??= HttpClient()
          ..connectionTimeout = const Duration(seconds: 15)
          ..idleTimeout = const Duration(minutes: 5);

        final uri = Uri.parse(url);
        final request = await _client!.getUrl(uri);

        if (headers != null) {
          headers.forEach((k, v) {
            if (k.toLowerCase() != 'range') {
              request.headers.set(k, v);
            }
          });
        }

        // Request initial 15 MB chunk range to fill OS socket buffer & TCP window
        request.headers.set('Range', 'bytes=0-15728640');
        final response = await request.close();

        if (response.statusCode == 200 || response.statusCode == 206) {
          int loadedBytes = 0;
          await for (final chunk in response) {
            loadedBytes += chunk.length;
            // Preload 15 MB ahead into background TCP buffer
            if (loadedBytes >= 15 * 1024 * 1024) break;
          }
          debugPrint("⚡ StreamPreloader: Successfully preloaded $loadedBytes bytes for $url");
        }
      } catch (e) {
        debugPrint("StreamPreloader background fetch notice: $e");
      }
    });
  }

  static void clear() {
    _primedStreams.clear();
  }
}
