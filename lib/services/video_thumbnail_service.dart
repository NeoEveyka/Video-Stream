import 'dart:convert';
import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:ffmpeg_kit_flutter_new_min_gpl/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new_min_gpl/return_code.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'domain_resolver_service.dart';

/// Systematic Video Thumbnail Extraction & Persistent Disk Cache Service
class VideoThumbnailService {
  static final VideoThumbnailService instance = VideoThumbnailService._();
  VideoThumbnailService._();

  static final Map<String, String> _memoryCache = {};
  static final Map<String, Future<String?>> _inFlight = {};
  static String? _cacheDirPath;

  /// Fast synchronous check for already cached thumbnail file
  static String? getCachedThumbnailPathSync(String videoUrl) {
    if (videoUrl.isEmpty) return null;
    final cached = _memoryCache[videoUrl];
    if (cached != null && File(cached).existsSync()) {
      return cached;
    }
    return null;
  }

  /// Systematic method to retrieve or extract a video thumbnail frame
  Future<String?> getThumbnail(
    String videoUrl, {
    Map<String, String>? headers,
  }) async {
    final cleanUrl = videoUrl.trim();
    if (cleanUrl.isEmpty) return null;

    // 1. In-memory check
    final memPath = _memoryCache[cleanUrl];
    if (memPath != null) {
      final f = File(memPath);
      if (f.existsSync() && f.lengthSync() > 0) {
        return memPath;
      }
    }

    // 2. Persistent disk cache check
    final hash = md5.convert(utf8.encode(cleanUrl)).toString();
    final cacheDir = await _getCacheDir();
    final targetFile = File(p.join(cacheDir, 'vthumb_$hash.jpg'));

    if (targetFile.existsSync() && targetFile.lengthSync() > 0) {
      _memoryCache[cleanUrl] = targetFile.path;
      return targetFile.path;
    }

    // 3. Deduplicate in-flight extractions
    if (_inFlight.containsKey(cleanUrl)) {
      return _inFlight[cleanUrl];
    }

    final future = _extractFrame(cleanUrl, targetFile, headers);
    _inFlight[cleanUrl] = future;

    try {
      final result = await future;
      return result;
    } finally {
      _inFlight.remove(cleanUrl);
    }
  }

  Future<String?> _extractFrame(
    String videoUrl,
    File targetFile,
    Map<String, String>? customHeaders,
  ) async {
    try {
      final targetPath = targetFile.path;
      final tempDir = targetFile.parent;
      if (!tempDir.existsSync()) {
        tempDir.createSync(recursive: true);
      }

      // Build safe headers for HotPic / Kiwi CDN
      final Map<String, String> resolvedHeaders = {};
      if (DomainResolverService.isHotPicUrl(videoUrl) ||
          videoUrl.contains('kiwi') ||
          videoUrl.contains('hotpic')) {
        resolvedHeaders['User-Agent'] =
            'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36';
        resolvedHeaders['Referer'] = 'https://hotpic2.cc/';
      } else if (videoUrl.contains('pimpbunny')) {
        resolvedHeaders['User-Agent'] =
            'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36';
        resolvedHeaders['Referer'] = 'https://pimpbunny.com/';
      }
      if (customHeaders != null) {
        resolvedHeaders.addAll(customHeaders);
      }

      String headerArg = '';
      if (resolvedHeaders.isNotEmpty) {
        final buffer = StringBuffer();
        resolvedHeaders.forEach((k, v) {
          buffer.write('$k: $v\r\n');
        });
        headerArg = '-headers "${buffer.toString()}" ';
      }

      // ── Attempt 1: Seek to 1.0 second for an action frame ──────────────
      final cmd1 =
          '$headerArg-ss 00:00:01 -i "$videoUrl" -vframes 1 -q:v 2 "$targetPath" -y';
      var session = await FFmpegKit.execute(cmd1);
      var returnCode = await session.getReturnCode();

      if (ReturnCode.isSuccess(returnCode) &&
          targetFile.existsSync() &&
          targetFile.lengthSync() > 0) {
        _memoryCache[videoUrl] = targetPath;
        return targetPath;
      }

      // ── Attempt 2: Seek to 0.2 second if video is very short ────────────
      final cmd2 =
          '$headerArg-ss 00:00:00.2 -i "$videoUrl" -vframes 1 -q:v 2 "$targetPath" -y';
      session = await FFmpegKit.execute(cmd2);
      returnCode = await session.getReturnCode();

      if (ReturnCode.isSuccess(returnCode) &&
          targetFile.existsSync() &&
          targetFile.lengthSync() > 0) {
        _memoryCache[videoUrl] = targetPath;
        return targetPath;
      }

      // ── Attempt 3: First available keyframe (-ss 00:00:00) ──────────────
      final cmd3 = '$headerArg-i "$videoUrl" -vframes 1 -q:v 3 "$targetPath" -y';
      session = await FFmpegKit.execute(cmd3);
      returnCode = await session.getReturnCode();

      if (ReturnCode.isSuccess(returnCode) &&
          targetFile.existsSync() &&
          targetFile.lengthSync() > 0) {
        _memoryCache[videoUrl] = targetPath;
        return targetPath;
      }
    } catch (e) {
      debugPrint("VideoThumbnailService extraction error for $videoUrl: $e");
    }

    return null;
  }

  Future<String> _getCacheDir() async {
    if (_cacheDirPath != null) return _cacheDirPath!;
    try {
      final temp = await getTemporaryDirectory();
      final dir = Directory(p.join(temp.path, 'video_thumbnails'));
      if (!dir.existsSync()) {
        dir.createSync(recursive: true);
      }
      _cacheDirPath = dir.path;
      return _cacheDirPath!;
    } catch (_) {
      return '';
    }
  }
}
