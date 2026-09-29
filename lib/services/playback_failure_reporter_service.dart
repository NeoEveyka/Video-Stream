import 'dart:async';
import 'package:flutter/foundation.dart';
import 'cloudflare_db_service.dart';

class PlaybackFailureReporterService {
  static final Set<String> _recentlyReportedUrls = {};

  /// Extract clean domain host from a given URL string
  static String extractDomain(String url) {
    if (url.isEmpty) return 'Unknown Domain';
    try {
      final uri = Uri.parse(url);
      if (uri.host.isNotEmpty) {
        return uri.host.replaceFirst(RegExp(r'^www\.'), '');
      }
    } catch (_) {}
    return 'Unknown Domain';
  }

  /// Automatically report a video playback error to the Admin console
  static Future<void> reportPlaybackFailure({
    required String url,
    required String error,
    String? linkTitle,
    String? userId,
    String? userName,
    String? userEmail,
  }) async {
    final cleanUrl = url.trim();
    if (cleanUrl.isEmpty) return;

    // Deduplicate: Don't spam if the same URL fails multiple times in short period
    if (_recentlyReportedUrls.contains(cleanUrl)) return;
    _recentlyReportedUrls.add(cleanUrl);

    // Auto-clear cache after 3 minutes so user can retry later if needed
    Timer(const Duration(minutes: 3), () {
      _recentlyReportedUrls.remove(cleanUrl);
    });

    final domain = extractDomain(cleanUrl);
    debugPrint('🚨 PlaybackFailureReporter: Auto-reporting broken stream ($domain) -> $error');

    try {
      await CloudflareDbService.instance.reportFailedPlayback(
        url: cleanUrl,
        errorMessage: error.isNotEmpty ? error : 'Playback stream failed or unplayable format',
        domain: domain,
        linkTitle: linkTitle ?? 'Untitled Video',
        userId: userId,
        userName: userName,
        userEmail: userEmail,
      );
    } catch (e) {
      debugPrint('PlaybackFailureReporter report error: $e');
    }
  }
}
