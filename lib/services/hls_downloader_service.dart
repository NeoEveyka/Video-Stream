import 'dart:async';
import 'dart:io';
import 'package:ffmpeg_kit_flutter_new_min_gpl/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new_min_gpl/return_code.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import '../utils/constants.dart';

class DownloadCancellationToken {
  bool isCancelled = false;

  void cancel() {
    isCancelled = true;
  }
}

class HlsQualityOption {
  final String label;
  final String streamUrl;
  final int resolutionHeight;

  HlsQualityOption({
    required this.label,
    required this.streamUrl,
    required this.resolutionHeight,
  });
}

class HlsDownloaderService {
  static const Map<String, String> _headers = {
    'User-Agent':
        'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/122.0.0.0 Safari/537.36',
    'Accept': '*/*',
    'Connection': 'keep-alive',
  };

  /// Parse all available video resolutions/qualities inside an .m3u8 master playlist
  static Future<List<HlsQualityOption>> parseHlsQualities(String m3u8Url,
      {Map<String, String>? headers}) async {
    final List<HlsQualityOption> options = [];
    final reqHeaders = headers ?? _headers;
    try {
      final uri = Uri.parse(m3u8Url);
      final res = await http
          .get(uri, headers: reqHeaders)
          .timeout(const Duration(seconds: 10));
      if (res.statusCode != 200) return [];

      final body = res.body;
      if (!body.contains('#EXT-X-STREAM-INF')) {
        options.add(HlsQualityOption(
          label: "Default HLS Stream",
          streamUrl: m3u8Url,
          resolutionHeight: 0,
        ));
        return options;
      }

      final lines = body.split('\n');
      final seenHeights = <int>{};

      for (int i = 0; i < lines.length - 1; i++) {
        final line = lines[i].trim();
        if (line.startsWith('#EXT-X-STREAM-INF:')) {
          final resMatch =
              RegExp(r'RESOLUTION=(\d+)x(\d+)', caseSensitive: false).firstMatch(line);
          int height = 0;
          if (resMatch != null) {
            height = int.tryParse(resMatch.group(2) ?? '0') ?? 0;
          }

          for (int j = i + 1; j < lines.length; j++) {
            final subLine = lines[j].trim();
            if (subLine.isNotEmpty && !subLine.startsWith('#')) {
              final subUrl =
                  subLine.startsWith('http') ? subLine : uri.resolve(subLine).toString();

              if (height > 0 && seenHeights.add(height)) {
                String displayLabel = "${height}p";
                if (height >= 2160) {
                  displayLabel = "4K Ultra HD (${height}p)";
                } else if (height >= 1440) {
                  displayLabel = "2K Quad HD (${height}p)";
                } else if (height >= 1080) {
                  displayLabel = "Full HD (${height}p)";
                } else if (height >= 720) {
                  displayLabel = "HD (${height}p)";
                } else {
                  displayLabel = "SD (${height}p)";
                }

                options.add(HlsQualityOption(
                  label: displayLabel,
                  streamUrl: subUrl,
                  resolutionHeight: height,
                ));
              } else if (height == 0) {
                options.add(HlsQualityOption(
                  label: "Stream Variant ${options.length + 1}",
                  streamUrl: subUrl,
                  resolutionHeight: 0,
                ));
              }
              break;
            }
          }
        }
      }

      options.sort((a, b) => b.resolutionHeight.compareTo(a.resolutionHeight));
      return options;
    } catch (_) {
      return [];
    }
  }

  /// Download an .m3u8 HLS stream by fetching all segment chunks (.ts)
  /// and merging them into a single playable MP4 file in Gallery/Downloads.
  ///
  /// Returns the saved file path on success, or null on failure/cancellation.
  static Future<String?> downloadHlsStream({
    required String m3u8Url,
    required String fileName,
    required void Function(double progress, String statusText) onProgress,
    DownloadCancellationToken? cancelToken,
    Map<String, String>? headers,
  }) async {
    final reqHeaders = headers ?? _headers;
    try {
      if (cancelToken?.isCancelled == true) return null;
      onProgress(0.01, "Parsing .m3u8 master playlist...");

      // 1. Fetch main m3u8 playlist content
      final uri = Uri.parse(m3u8Url);
      final res = await http.get(uri, headers: reqHeaders).timeout(const Duration(seconds: 15));
      if (res.statusCode != 200) {
        // 401/403 = token expired
        onProgress(0.0, "Playlist fetch failed (${res.statusCode}) — URL may have expired.");
        return null;
      }

      String playlistBody = res.body;
      Uri baseUri = uri;

      if (cancelToken?.isCancelled == true) return null;

      // 2. Check if master playlist containing variant sub-playlists (#EXT-X-STREAM-INF)
      if (playlistBody.contains('#EXT-X-STREAM-INF')) {
        onProgress(0.05, "Selecting highest resolution stream...");
        final subPlaylistUrl = _selectBestSubPlaylist(playlistBody, baseUri);
        if (subPlaylistUrl != null) {
          final subUri = Uri.parse(subPlaylistUrl);
          final subRes = await http.get(subUri, headers: reqHeaders).timeout(const Duration(seconds: 15));
          if (subRes.statusCode == 200) {
            playlistBody = subRes.body;
            baseUri = subUri;
          } else {
            onProgress(0.0, "Sub-playlist fetch failed (${subRes.statusCode}) — URL expired.");
            return null;
          }
        }
      }

      if (cancelToken?.isCancelled == true) return null;

      // 3. Extract all segment URLs (.ts or video chunk URLs)
      final segmentUrls = _extractSegmentUrls(playlistBody, baseUri);
      if (segmentUrls.isEmpty) {
        return null;
      }

      final tempDir = await getTemporaryDirectory();
      final timeMs = DateTime.now().millisecondsSinceEpoch;
      final hlsWorkingDir = Directory("${tempDir.path}/hls_$timeMs");
      await hlsWorkingDir.create(recursive: true);

      final totalSegments = segmentUrls.length;
      onProgress(0.05, "Found $totalSegments video segments. Maximizing download speed...");

      final List<String> downloadedSegmentPaths = List.filled(totalSegments, '');
      int completedCount = 0;
      int failedCount = 0;
      int nextIndexToStart = 0;
      int lastReportedPercent = -1;
      final int maxAllowedFailures = (totalSegments * 0.20).ceil().clamp(2, 20);

      final client = http.Client();
      const maxConcurrency = 32;

      Future<void> downloadWorker() async {
        while (nextIndexToStart < totalSegments) {
          if (cancelToken?.isCancelled == true) return;
          final index = nextIndexToStart++;
          final segUrl = segmentUrls[index];
          final segFile = File("${hlsWorkingDir.path}/seg_$index.ts");

          bool success = false;
          try {
            final r = await client
                .get(Uri.parse(segUrl), headers: reqHeaders)
                .timeout(const Duration(seconds: 15));
            if (r.statusCode == 200) {
              await segFile.writeAsBytes(r.bodyBytes, flush: true);
              success = true;
            } else {
              final proxySegUrl = '${AppConstants.cloudflareWorkerUrl}/proxy?url=${Uri.encodeComponent(segUrl)}';
              final rProxy = await client
                  .get(Uri.parse(proxySegUrl), headers: reqHeaders)
                  .timeout(const Duration(seconds: 15));
              if (rProxy.statusCode == 200) {
                await segFile.writeAsBytes(rProxy.bodyBytes, flush: true);
                success = true;
              }
            }
          } catch (_) {}

          if (cancelToken?.isCancelled == true) return;

          completedCount++;
          if (success) {
            downloadedSegmentPaths[index] = segFile.path;
          } else {
            failedCount++;
          }

          final progress = 0.05 + (0.85 * (completedCount / totalSegments));
          final percent = (progress * 100).toInt();

          if (percent != lastReportedPercent) {
            lastReportedPercent = percent;
            onProgress(progress,
                "🚀 Speed Download: $completedCount / $totalSegments ($percent%)");
          }
        }
      }

      try {
        final activeWorkers = totalSegments < maxConcurrency ? totalSegments : maxConcurrency;
        final workerFutures = List.generate(activeWorkers, (_) => downloadWorker());
        await Future.wait(workerFutures);
      } finally {
        client.close();
      }

      if (cancelToken?.isCancelled == true) {
        try { await hlsWorkingDir.delete(recursive: true); } catch (_) {}
        return null;
      }

      if (failedCount >= maxAllowedFailures) {
        onProgress(0.0, "Too many segments failed ($failedCount).");
        try { await hlsWorkingDir.delete(recursive: true); } catch (_) {}
        return null;
      }

      onProgress(0.92, "⚡ Assembling segments into standard Gallery MP4...");

      final tempRawFile = File("${tempDir.path}/raw_$timeMs.ts");
      final rawSink = tempRawFile.openWrite();

      for (int i = 0; i < totalSegments; i++) {
        final segPath = downloadedSegmentPaths[i];
        if (segPath.isNotEmpty) {
          final segFile = File(segPath);
          if (await segFile.exists()) {
            await rawSink.addStream(segFile.openRead());
          }
        }
      }
      await rawSink.flush();
      await rawSink.close();

      try { await hlsWorkingDir.delete(recursive: true); } catch (_) {}

      final tempMp4File = File("${tempDir.path}/hls_out_$timeMs.mp4");

      // Fast FFmpeg lossless container remuxing (TS -> MP4 with +faststart) (<1s)
      File finalFileToSave = tempRawFile;
      try {
        final session = await FFmpegKit.execute(
          '-y -i "${tempRawFile.path}" -c copy -movflags +faststart "${tempMp4File.path}"'
        );
        final returnCode = await session.getReturnCode();
        if (ReturnCode.isSuccess(returnCode) && await tempMp4File.exists()) {
          finalFileToSave = tempMp4File;
          try { await tempRawFile.delete(); } catch (_) {}
        }
      } catch (e) {
        debugPrint("FFmpeg HLS remuxing fallback to raw TS: $e");
      }

      onProgress(0.98, "Saving MP4 video to Gallery...");

      // 4. Save merged MP4 file to DCIM / Movies / Gallery
      final savedPath = await _saveToGalleryAndScan(finalFileToSave, fileName);
      onProgress(1.0, "HLS video downloaded to Gallery!");
      return savedPath;
    } catch (e) {
      return null;
    }
  }

  static String? _selectBestSubPlaylist(String body, Uri baseUri) {
    final lines = body.split('\n');
    int bestHeight = 0;
    String? bestUrl;

    for (int i = 0; i < lines.length - 1; i++) {
      final line = lines[i].trim();
      if (line.startsWith('#EXT-X-STREAM-INF:')) {
        final resMatch =
            RegExp(r'RESOLUTION=(\d+)x(\d+)', caseSensitive: false).firstMatch(line);
        int height = 0;
        if (resMatch != null) {
          height = int.tryParse(resMatch.group(2) ?? '0') ?? 0;
        }

        for (int j = i + 1; j < lines.length; j++) {
          final subLine = lines[j].trim();
          if (subLine.isNotEmpty && !subLine.startsWith('#')) {
            if (height >= bestHeight || bestUrl == null) {
              bestHeight = height;
              bestUrl =
                  subLine.startsWith('http') ? subLine : baseUri.resolve(subLine).toString();
            }
            break;
          }
        }
      }
    }
    return bestUrl;
  }

  static List<String> _extractSegmentUrls(String body, Uri baseUri) {
    final List<String> urls = [];
    final lines = body.split('\n');

    for (final rawLine in lines) {
      final line = rawLine.trim();
      if (line.isNotEmpty && !line.startsWith('#')) {
        if (line.startsWith('http')) {
          urls.add(line);
        } else {
          urls.add(baseUri.resolve(line).toString());
        }
      }
    }
    return urls;
  }

  static Future<String> _saveToGalleryAndScan(dynamic fileOrBytes, String fileName) async {
    String savedPath = '';
    final candidateDirs = [
      "/storage/emulated/0/Download/LinkSaver",
      "/storage/emulated/0/Download",
      "/storage/emulated/0/DCIM/Camera",
      "/storage/emulated/0/DCIM/LinkSaver",
      "/storage/emulated/0/Movies/LinkSaver",
      "/storage/emulated/0/Android/data/video.play.in.link_saver/files/Download",
    ];

    for (final dirPath in candidateDirs) {
      try {
        final dir = Directory(dirPath);
        if (!await dir.exists()) {
          await dir.create(recursive: true);
        }
        final filePath = "$dirPath/$fileName";
        final file = File(filePath);

        if (fileOrBytes is File) {
          await fileOrBytes.copy(filePath);
        } else if (fileOrBytes is Uint8List) {
          await file.writeAsBytes(fileOrBytes, flush: true);
        } else if (fileOrBytes is List<int>) {
          await file.writeAsBytes(Uint8List.fromList(fileOrBytes), flush: true);
        }

        savedPath = filePath;

        // Trigger MediaScanner with explicit video/mp4 MIME type for instant Gallery thumbnail generation
        if (Platform.isAndroid) {
          try {
            const MethodChannel('video.play.in.link_saver/media_scanner')
                .invokeMethod('scanFile', {
              'path': filePath,
              'mimeType': 'video/mp4',
            }).catchError((_) => null);
          } catch (_) {}
        }

        break;
      } catch (_) {}
    }

    if (savedPath.isNotEmpty) return savedPath;

    final tempDir = Directory.systemTemp;
    final fallbackFile = File("${tempDir.path}/$fileName");
    if (fileOrBytes is File) {
      await fileOrBytes.copy(fallbackFile.path);
    } else if (fileOrBytes is Uint8List) {
      await fallbackFile.writeAsBytes(fileOrBytes, flush: true);
    } else if (fileOrBytes is List<int>) {
      await fallbackFile.writeAsBytes(Uint8List.fromList(fileOrBytes), flush: true);
    }
    if (Platform.isAndroid) {
      try {
        const MethodChannel('video.play.in.link_saver/media_scanner')
            .invokeMethod('scanFile', {
          'path': fallbackFile.path,
          'mimeType': 'video/mp4',
        }).catchError((_) => null);
      } catch (_) {}
    }
    return fallbackFile.path;
  }
}
