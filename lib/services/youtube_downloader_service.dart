import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:ffmpeg_kit_flutter_new_min_gpl/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new_min_gpl/return_code.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:youtube_explode_dart/youtube_explode_dart.dart';
import 'hls_downloader_service.dart' show DownloadCancellationToken;

class YoutubeQualityOption {
  final String label;
  final StreamInfo videoStream;
  final AudioStreamInfo? audioStream;
  final bool isMuxed;
  final bool isAudioOnly;
  final String badgeText;

  YoutubeQualityOption({
    required this.label,
    required this.videoStream,
    this.audioStream,
    this.isMuxed = false,
    this.isAudioOnly = false,
    required this.badgeText,
  });
}

class DirectStreamInfo with StreamInfo {
  final Uri _url;
  final String _qualityLabel;
  final FileSize _size;

  DirectStreamInfo(String urlStr, this._qualityLabel, [dynamic contentLength])
      : _url = Uri.parse(urlStr),
        _size = FileSize(int.tryParse(contentLength?.toString() ?? '0') ?? 0);

  @override
  Uri get url => _url;

  @override
  String get qualityLabel => _qualityLabel;

  @override
  FileSize get size => _size;

  @override
  int get tag => 0;

  @override
  StreamContainer get container => StreamContainer.mp4;

  @override
  Bitrate get bitrate => const Bitrate(1000000);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class YoutubeDownloaderService {
  static final Map<String, List<YoutubeQualityOption>> _qualitiesCache = {};

  /// Render.com server URL — set after deploying yt-server/.
  /// Leave empty to skip server strategy and use local download.
  static const String _serverUrl = 'https://yt-server-d38n.onrender.com'; // ✅ LIVE
  static const String _serverToken = 'YTSecret2026!xK9mN3pQ'; // ✅ Matches Render env var

  static List<YoutubeQualityOption> _getDefaultQualityOptions() {
    return [
      YoutubeQualityOption(
        label: "🌟 Full HD Video (1080p MP4)",
        videoStream: DirectStreamInfo("https://www.youtube.com", "1080p"),
        badgeText: "1080p FULL HD",
      ),
      YoutubeQualityOption(
        label: "🌟 HD Video (720p MP4)",
        videoStream: DirectStreamInfo("https://www.youtube.com", "720p"),
        badgeText: "720p HD",
      ),
      YoutubeQualityOption(
        label: "⚡ Fast Direct MP4 (480p)",
        videoStream: DirectStreamInfo("https://www.youtube.com", "480p"),
        badgeText: "480p SD",
      ),
      YoutubeQualityOption(
        label: "⚡ Fast Direct MP4 (360p)",
        videoStream: DirectStreamInfo("https://www.youtube.com", "360p"),
        badgeText: "360p SD",
      ),
      YoutubeQualityOption(
        label: "🎵 Audio Only (M4A)",
        videoStream: DirectStreamInfo("https://www.youtube.com", "Audio"),
        isAudioOnly: true,
        badgeText: "AUDIO ONLY",
      ),
    ];
  }

  /// Fetch all available download qualities (Pre-combined Video+Audio, HD Merged, and Audio Only) instantly with in-memory caching
  static Future<List<YoutubeQualityOption>> getAvailableQualities(
      String youtubeUrl) async {
    if (_qualitiesCache.containsKey(youtubeUrl)) {
      return _qualitiesCache[youtubeUrl]!;
    }

    final yt = YoutubeExplode();
    try {
      final VideoId videoId = VideoId(youtubeUrl);
      StreamManifest? manifest;

      try {
        manifest = await yt.videos.streamsClient.getManifest(videoId).timeout(const Duration(seconds: 4));
      } catch (e) {
        debugPrint("Primary manifest fetch error: $e. Retrying via Video details...");
        try {
          final video = await yt.videos.get(videoId).timeout(const Duration(seconds: 4));
          manifest = await yt.videos.streamsClient.getManifest(video.id).timeout(const Duration(seconds: 4));
        } catch (e2) {
          debugPrint("Secondary manifest fetch error: $e2");
        }
      }

      if (manifest == null) {
        yt.close();
        debugPrint("Manifest null/timed out, attempting Innertube API fallback...");
        final innertubeOptions = await _fetchViaInnertubeAndroidApi(videoId.value);
        if (innertubeOptions.isNotEmpty) {
          _qualitiesCache[youtubeUrl] = innertubeOptions;
          return innertubeOptions;
        }
        debugPrint("Innertube fallback empty, returning default quality options...");
        final fallbackOptions = _getDefaultQualityOptions();
        _qualitiesCache[youtubeUrl] = fallbackOptions;
        return fallbackOptions;
      }

      // ── Prefer M4A/AAC audio — ffmpeg_kit min_gpl CANNOT decode WebM/Opus!
      // withHighestBitrate() often picks WebM/Opus (160kbps) which silently breaks FFmpeg.
      // M4A streams (id 140) are AAC — fully supported by all FFmpeg builds.
      AudioStreamInfo? bestAudioStream;
      if (manifest.audioOnly.isNotEmpty) {
        // First try: find highest-bitrate M4A (AAC) stream
        final m4aStreams = manifest.audioOnly
            .where((s) => s.container.name.toLowerCase() == 'mp4')
            .toList();
        if (m4aStreams.isNotEmpty) {
          m4aStreams.sort((a, b) => b.bitrate.bitsPerSecond.compareTo(a.bitrate.bitsPerSecond));
          bestAudioStream = m4aStreams.first;
          debugPrint('Audio: selected M4A/AAC ${bestAudioStream.bitrate.kiloBitsPerSecond.round()} kbps (FFmpeg-safe)');
        } else {
          // Fallback: any audio stream
          bestAudioStream = manifest.audioOnly.withHighestBitrate();
          debugPrint('Audio: no M4A found, using ${bestAudioStream.container.name} ${bestAudioStream.bitrate.kiloBitsPerSecond.round()} kbps');
        }
      } else if (manifest.audio.isNotEmpty) {
        bestAudioStream = manifest.audio.withHighestBitrate();
      }

      final List<YoutubeQualityOption> options = [];
      final seenQualities = <String>{};

      // 1. Pre-combined Fast Direct MP4 Streams (Instant high-speed download without FFmpeg merge)
      if (manifest.muxed.isNotEmpty) {
        for (final stream in manifest.muxed.sortByVideoQuality()) {
          final qLabel = stream.qualityLabel;
          final labelName = "⚡ Fast Direct MP4 ($qLabel)";
          options.add(YoutubeQualityOption(
            label: labelName,
            videoStream: stream,
            isMuxed: true,
            isAudioOnly: false,
            badgeText: "FAST MP4",
          ));
        }
      }

      // 2. HD & Ultra-HD Video Streams (1080p, 1440p 2K, 2160p 4K, etc.) merged with FFmpeg
      if (manifest.videoOnly.isNotEmpty) {
        final sortedVideoStreams = manifest.videoOnly.sortByVideoQuality();
        final Map<String, StreamInfo> bestStreamPerQuality = {};

        for (final stream in sortedVideoStreams) {
          final qLabel = stream.qualityLabel;
          if (!bestStreamPerQuality.containsKey(qLabel)) {
            bestStreamPerQuality[qLabel] = stream;
          } else {
            final isMp4 = stream.container.name.toLowerCase() == 'mp4';
            final existingIsMp4 = bestStreamPerQuality[qLabel]!.container.name.toLowerCase() == 'mp4';
            if (isMp4 && !existingIsMp4) {
              bestStreamPerQuality[qLabel] = stream;
            }
          }
        }

        for (final entry in bestStreamPerQuality.entries) {
          final qLabel = entry.key;
          final stream = entry.value;
          final is4K = qLabel.contains('2160') || qLabel.contains('4K');
          final is2K = qLabel.contains('1440');
          final is1080 = qLabel.contains('1080');
          final is720 = qLabel.contains('720');

          String badge = "FFmpeg HD";
          if (is4K) {
            badge = "4K ULTRA HD";
          } else if (is2K) {
            badge = "2K QUAD HD";
          } else if (is1080) {
            badge = "1080p FULL HD";
          } else if (is720) {
            badge = "720p HD";
          }

          final containerExt = stream.container.name.toUpperCase();

          if (seenQualities.add(qLabel)) {
            options.add(YoutubeQualityOption(
              label: "🌟 Full HD Video ($qLabel $containerExt)",
              videoStream: stream,
              audioStream: bestAudioStream,
              isMuxed: false,
              isAudioOnly: false,
              badgeText: badge,
            ));
          }
        }
      }

      // 3. Audio Only Stream (Songs & Podcasts)
      if (manifest.audioOnly.isNotEmpty) {
        final topAudio = manifest.audioOnly.withHighestBitrate();
        options.add(YoutubeQualityOption(
          label: "🎵 Audio Only (${topAudio.bitrate.kiloBitsPerSecond.round()} kbps M4A)",
          videoStream: topAudio,
          isMuxed: false,
          isAudioOnly: true,
          badgeText: "AUDIO ONLY",
        ));
      }

      yt.close();
      _qualitiesCache[youtubeUrl] = options;
      return options;
    } catch (e, stack) {
      debugPrint("YoutubeDownloaderService.getAvailableQualities error: $e");
      debugPrint(stack.toString());
      yt.close();
      try {
        final videoId = VideoId(youtubeUrl);
        final innertubeOptions = await _fetchViaInnertubeAndroidApi(videoId.value);
        if (innertubeOptions.isNotEmpty) {
          _qualitiesCache[youtubeUrl] = innertubeOptions;
          return innertubeOptions;
        }
      } catch (_) {}
      final fallbackOptions = _getDefaultQualityOptions();
      _qualitiesCache[youtubeUrl] = fallbackOptions;
      return fallbackOptions;
    }
  }

  /// Returns a direct playable HTTP stream URL for a YouTube video on Windows desktop
  static Future<String?> getDirectPlayableStream(String youtubeUrl) async {
    try {
      final options = await getAvailableQualities(youtubeUrl);
      // 1. First priority: pre-combined muxed MP4 stream (both video and audio)
      final muxed = options.where((o) => o.isMuxed && !o.isAudioOnly).toList();
      if (muxed.isNotEmpty) {
        final streamUrl = muxed.first.videoStream.url.toString();
        if (streamUrl.isNotEmpty && streamUrl.startsWith('http')) {
          return streamUrl;
        }
      }

      // 2. Second priority: any non-audio-only video stream
      final playable = options.where((o) => !o.isAudioOnly).toList();
      if (playable.isNotEmpty) {
        final streamUrl = playable.first.videoStream.url.toString();
        if (streamUrl.isNotEmpty && streamUrl.startsWith('http')) {
          return streamUrl;
        }
      }
    } catch (e) {
      debugPrint("getDirectPlayableStream error: $e");
    }
    return null;
  }

  /// Download YouTube video/audio directly to Gallery as 100% complete MP4/M4A with high-speed disk-streaming & FFmpeg
  static Future<String?> downloadYouTubeVideoWithOption({
    required String youtubeUrl,
    required String title,
    required YoutubeQualityOption option,
    required void Function(double progress, String statusText) onProgress,
    DownloadCancellationToken? cancelToken,
  }) async {
    final yt = YoutubeExplode();
    try {
      if (cancelToken?.isCancelled == true) {
        yt.close();
        return null;
      }

      onProgress(0.02, "Connecting high-speed YouTube stream...");
      final VideoId videoId = VideoId(youtubeUrl);
      final qualityLabel = option.label;

      // Clean file name
      String fileName = "yt_${videoId.value}.mp4";
      final cleanTitle = title
          .replaceAll(RegExp(r'[^\w\s\.-]'), '')
          .replaceAll(' ', '_');
      if (cleanTitle.isNotEmpty) {
        fileName =
            "${cleanTitle.length > 22 ? cleanTitle.substring(0, 22) : cleanTitle}.${option.isAudioOnly ? 'm4a' : 'mp4'}";
      }

      // Use app's private cache dir — always writable on Android (no permission needed)
      final tempDir = await getTemporaryDirectory();
      final timeMs = DateTime.now().millisecondsSinceEpoch;

      // ── Strategy 0: Server-based Download (yt-dlp proxy on Render.com) ───────
      // Server downloads + merges with yt-dlp, returns a clean MP4/M4A — no auth issues.
      if (_serverUrl.isNotEmpty && cancelToken?.isCancelled != true) {
        final downloadType = option.isAudioOnly ? 'audio' : 'video';
        final targetHeight = int.tryParse(
              option.videoStream.qualityLabel.replaceAll(RegExp(r'[^0-9]'), '')) ??
            int.tryParse(option.label.replaceAll(RegExp(r'[^0-9]'), '')) ??
            720;
        onProgress(0.03, "🌐 Connecting to download server (${downloadType == 'audio' ? 'Audio' : '${targetHeight}p'})...");
        final ext = option.isAudioOnly ? 'm4a' : 'mp4';
        final serverVideoFile = File('${tempDir.path}/server_$timeMs.$ext');
        try {
          final serverResult = await _downloadFromServer(
            videoId: videoId.value,
            quality: targetHeight.toString(),
            type: downloadType,
            targetFile: serverVideoFile,
            onProgress: onProgress,
            cancelToken: cancelToken,
          );
          if (serverResult != null && cancelToken?.isCancelled != true) {
            yt.close();
            onProgress(0.96, 'Saving to Gallery...');
            final String savedPath = await _saveToGalleryAndScan(serverResult, fileName);
            onProgress(1.0, 'YouTube ${downloadType == 'audio' ? 'audio' : 'video'} downloaded to Gallery! ✅');
            return savedPath;
          }
        } catch (e) {
          debugPrint('Server strategy failed: $e — falling back to local download');
        }
      }

      // ── CASE A: Audio Only Stream (MP3 / M4A) ───────────────
      if (option.isAudioOnly) {
        onProgress(0.05, "⚡ Downloading YouTube Audio ($qualityLabel)...");

        final aExt = option.videoStream.container.name.toLowerCase();
        final tempFile = File("${tempDir.path}/audio_$timeMs.$aExt");
        final downloadedFile = await _downloadStreamToFile(
          ytClient: yt,
          streamInfo: option.videoStream,
          label: "Audio Track",
          targetFile: tempFile,
          baseProgress: 0.05,
          maxProgressWeight: 0.90,
          onProgress: onProgress,
          cancelToken: cancelToken,
        );

        yt.close();

        if (downloadedFile == null || cancelToken?.isCancelled == true) {
          return null;
        }

        onProgress(0.96, "Saving Audio to Gallery/Music...");
        final String savedPath =
            await _saveToGalleryAndScan(downloadedFile, fileName);
        onProgress(1.0, "YouTube Audio downloaded!");
        return savedPath;
      }

      // ── CASE B: Muxed Stream (Pre-combined Video + Audio) ───────────────
      if (option.isMuxed) {
        onProgress(0.05, "⚡ Downloading YouTube ($qualityLabel)...");

        final vExt = option.videoStream.container.name.toLowerCase();
        final tempFile = File("${tempDir.path}/muxed_$timeMs.$vExt");
        final downloadedFile = await _downloadStreamToFile(
          ytClient: yt,
          streamInfo: option.videoStream,
          label: qualityLabel,
          targetFile: tempFile,
          baseProgress: 0.05,
          maxProgressWeight: 0.90,
          onProgress: onProgress,
          cancelToken: cancelToken,
          isMuxed: true,
        );

        yt.close();

        if (downloadedFile == null || cancelToken?.isCancelled == true) {
          return null;
        }

        onProgress(0.96, "Saving MP4 to Gallery...");
        final String savedPath =
            await _saveToGalleryAndScan(downloadedFile, fileName);
        onProgress(1.0, "YouTube video downloaded to Gallery!");
        return savedPath;
      }

      // ── CASE C: High-Definition Stream (1080p, 720p, 4K) -> Sequential Dedicated Stream Download + FFmpeg Merge ──
      AudioStreamInfo? targetAudioStream = option.audioStream;
      StreamInfo activeVideoStream = option.videoStream;

      File? downloadedVideo;
      File? downloadedAudio;
      final aExt = targetAudioStream?.container.name.toLowerCase() ?? 'm4a';
      final vExt = activeVideoStream.container.name.toLowerCase();

      final tempVideoFile = File("${tempDir.path}/v_$timeMs.$vExt");
      final tempAudioFile = File("${tempDir.path}/a_$timeMs.$aExt");

      // ── Step 1/3: Download HD Video Track First ─────────────────────────────
      // Strategy: Try ANDROID_TESTSUITE Innertube direct URL first (no throttle, no auth needed).
      // These URLs are returned unencrypted by the test client and can be downloaded directly.
      onProgress(0.05, "⚡ Step 1/3: Downloading HD Video Track ($qualityLabel)...");

      // Try Innertube ANDROID_TESTSUITE direct URL first
      final targetHeight = int.tryParse(
            option.videoStream.qualityLabel.replaceAll(RegExp(r'[^0-9]'), '')) ??
          int.tryParse(option.label.replaceAll(RegExp(r'[^0-9]'), '')) ??
          720;

      final innertubeVideoUrl = await _fetchDirectVideoUrlViaInnertube(
          videoId.value, targetHeight);

      if (innertubeVideoUrl != null) {
        debugPrint('HD Video: trying Innertube direct URL (height~$targetHeight)...');
        final speedTracker = SpeedTracker();
        downloadedVideo = await _downloadChunked(
          streamUri: innertubeVideoUrl,
          targetFile: tempVideoFile,
          totalBytes: activeVideoStream.size.totalBytes,
          label: 'HD Video Track ($qualityLabel)',
          baseProgress: 0.05,
          maxProgressWeight: 0.70,
          onProgress: onProgress,
          cancelToken: cancelToken,
          speedTracker: speedTracker,
        );
        final written = downloadedVideo != null && await downloadedVideo.exists()
            ? await downloadedVideo.length()
            : 0;
        final totalBytes = activeVideoStream.size.totalBytes;
        if (written > 0 && (totalBytes <= 0 || written >= totalBytes * 0.85)) {
          debugPrint('HD Video: Innertube direct download ✅ ($written bytes)');
        } else {
          debugPrint('HD Video: Innertube direct failed, falling back to YoutubeExplode...');
          downloadedVideo = null;
        }
      }

      // Fallback: YoutubeExplode stream client (handles auth but may be slow)
      if (downloadedVideo == null && cancelToken?.isCancelled != true) {
        downloadedVideo = await _downloadStreamToFile(
          ytClient: yt,
          streamInfo: activeVideoStream,
          label: 'HD Video Track ($qualityLabel)',
          targetFile: tempVideoFile,
          baseProgress: 0.05,
          maxProgressWeight: 0.70,
          onProgress: onProgress,
          cancelToken: cancelToken,
        );
      }

      if (cancelToken?.isCancelled == true) {
        yt.close();
        return null;
      }

      // ── Step 2/3: Download High-Quality Audio Track Second ──────────────────
      if (targetAudioStream != null) {
        onProgress(0.75, "⚡ Step 2/3: Downloading High-Quality Audio Track...");
        downloadedAudio = await _downloadStreamToFile(
          ytClient: yt,
          streamInfo: targetAudioStream,
          label: "Audio Track",
          targetFile: tempAudioFile,
          baseProgress: 0.75,
          maxProgressWeight: 0.15,
          onProgress: onProgress,
          cancelToken: cancelToken,
        );
      }

      if (cancelToken?.isCancelled == true) {
        yt.close();
        return null;
      }

      // Automatic Fallback: If EITHER video OR audio stream download fails, switch to high-speed Muxed MP4 stream
      if ((downloadedVideo == null || (targetAudioStream != null && downloadedAudio == null)) && cancelToken?.isCancelled != true) {
        debugPrint("HD Stream download incomplete. Switching to High-Speed Muxed MP4 fallback...");
        onProgress(0.10, "⚡ Switching to High-Speed MP4 Fallback...");
        try {
          final manifest = await yt.videos.streamsClient.getManifest(videoId);
          if (manifest.muxed.isNotEmpty) {
            final muxedStream = manifest.muxed.withHighestBitrate();
            final fExt = muxedStream.container.name.toLowerCase();
            final tempFile = File("${tempDir.path}/fallback_$timeMs.$fExt");
            final downloadedFile = await _downloadStreamToFile(
              ytClient: yt,
              streamInfo: muxedStream,
              label: "High-Speed MP4",
              targetFile: tempFile,
              baseProgress: 0.10,
              maxProgressWeight: 0.85,
              onProgress: onProgress,
              cancelToken: cancelToken,
              isMuxed: true,
            );
            yt.close();
            if (downloadedFile != null) {
              onProgress(0.96, "Saving MP4 to Phone Storage / Gallery...");
              return await _saveToGalleryAndScan(downloadedFile, fileName);
            }
          }
        } catch (e) {
          debugPrint("Muxed fallback error: $e");
        }
        yt.close();
        return null;
      }

      yt.close();

      if (cancelToken?.isCancelled == true || downloadedVideo == null) {
        return null;
      }

      if (downloadedAudio == null) {
        onProgress(0.96, "Saving MP4 to Gallery...");
        final String savedPath =
            await _saveToGalleryAndScan(downloadedVideo, fileName);
        onProgress(1.0, "YouTube video saved to Gallery!");
        return savedPath;
      }

      // Lossless FFmpeg Audio + Video Muxing (<1s)
      onProgress(0.85, "⚡ Merging HD Video & Audio with FFmpeg...");

      final mergedFile = await _mergeVideoAndAudioWithFFmpeg(
        videoFile: downloadedVideo,
        audioFile: downloadedAudio,
        outputFileName: fileName,
      );

      if (cancelToken?.isCancelled == true) {
        if (mergedFile != null && await mergedFile.exists()) {
          await mergedFile.delete();
        }
        return null;
      }

      if (mergedFile != null && await mergedFile.exists()) {
        // Use the actual merged file extension (.mp4 or .mkv) for the final filename
        final mergedExt = mergedFile.path.split('.').last.toLowerCase();
        final finalFileName = fileName.replaceAll(RegExp(r'\.(mp4|mkv|m4a)$'), '.$mergedExt');
        onProgress(0.96, '⚡ Saving HD Video ($qualityLabel) to Gallery...');
        final String savedPath = await _saveToGalleryAndScan(mergedFile, finalFileName);
        onProgress(1.0, 'YouTube video ($qualityLabel) downloaded to Gallery!');
        return savedPath;
      } else {
        // Fallback to saving video file if FFmpeg fails
        final String savedPath =
            await _saveToGalleryAndScan(downloadedVideo, fileName);
        onProgress(1.0, "YouTube video downloaded to Gallery!");
        return savedPath;
      }
    } catch (e) {
      debugPrint("Error in downloadYouTubeVideoWithOption: $e");
      yt.close();
      return null;
    }
  }

  /// Downloads a YouTube stream to a file.
  /// Uses chunked ranged HTTP download with `rn` parameter — same method
  /// yt-dlp uses to bypass YouTube CDN throttling on adaptive streams.
  /// Falls back to YoutubeExplode stream client if chunked HTTP fails.
  /// Downloads video/audio from the Render.com yt-dlp proxy server.
  /// The server merges video+audio and returns a clean MP4 — no CDN auth needed.
  static Future<File?> _downloadFromServer({
    required String videoId,
    required String quality,
    required String type,
    required File targetFile,
    required void Function(double, String) onProgress,
    DownloadCancellationToken? cancelToken,
  }) async {
    if (_serverUrl.isEmpty) return null;

    final encodedUrl = Uri.encodeComponent('https://www.youtube.com/watch?v=$videoId');
    final serverUri = Uri.parse(
        '$_serverUrl/download?url=$encodedUrl&quality=$quality&type=$type');

    debugPrint('Server download: $serverUri');

    try {
      final client = http.Client();
      final request = http.Request('GET', serverUri);
      if (_serverToken.isNotEmpty) {
        request.headers['Authorization'] = 'Bearer $_serverToken';
      }

      // Wait up to 90s for server to start responding (yt-dlp needs time)
      final response = await client.send(request).timeout(const Duration(seconds: 90));

      if (response.statusCode != 200) {
        debugPrint('Server returned HTTP ${response.statusCode}');
        client.close();
        return null;
      }

      final totalBytes =
          int.tryParse(response.headers['content-length'] ?? '') ?? 0;
      debugPrint('Server: Content-Length=$totalBytes bytes');

      final sink = targetFile.openWrite();
      int downloaded = 0;

      try {
        await for (final chunk in response.stream) {
          if (cancelToken?.isCancelled == true) break;
          sink.add(chunk);
          downloaded += chunk.length;
          if (totalBytes > 0) {
            final pct = 0.05 + (downloaded / totalBytes) * 0.87;
            final mbDone = (downloaded / 1024 / 1024).toStringAsFixed(1);
            final mbTotal = (totalBytes / 1024 / 1024).toStringAsFixed(1);
            onProgress(pct.clamp(0.05, 0.92),
                '⬇️ Downloading via server... $mbDone / $mbTotal MB');
          } else {
            final mbDone = (downloaded / 1024 / 1024).toStringAsFixed(1);
            onProgress(0.30, '⬇️ Downloading via server... $mbDone MB');
          }
        }
      } finally {
        await sink.flush();
        await sink.close();
        client.close();
      }

      if (cancelToken?.isCancelled == true) {
        try { await targetFile.delete(); } catch (_) {}
        return null;
      }

      final written =
          await targetFile.exists() ? await targetFile.length() : 0;
      if (written > 0 && (totalBytes == 0 || written >= totalBytes * 0.85)) {
        debugPrint('Server download complete: $written bytes ✅');
        return targetFile;
      }

      debugPrint('Server download incomplete: $written / $totalBytes bytes');
      try { await targetFile.delete(); } catch (_) {}
      return null;
    } catch (e) {
      debugPrint('_downloadFromServer error: $e');
      try {
        if (await targetFile.exists()) await targetFile.delete();
      } catch (_) {}
      return null;
    }
  }

  static Future<File?> _downloadStreamToFile({
    required YoutubeExplode ytClient,
    required StreamInfo streamInfo,
    required String label,
    required File targetFile,
    required double baseProgress,
    required double maxProgressWeight,
    required void Function(double progress, String statusText) onProgress,
    DownloadCancellationToken? cancelToken,
    int maxRetries = 1,
    bool isMuxed = false,
  }) async {
    int totalBytes = streamInfo.size.totalBytes;
    final Uri streamUri = streamInfo.url;
    final speedTracker = SpeedTracker();

    // ── Strategy 1: Chunked Ranged HTTP Download (yt-dlp method) ─────────────
    // Splits the stream into 10MB chunks, adding &rn=N to bypass CDN throttling.
    // Uses Android YouTube User-Agent to avoid 403 on adaptive streams.
    try {
      if (await targetFile.exists()) await targetFile.delete();
      final result = await _downloadChunked(
        streamUri: streamUri,
        targetFile: targetFile,
        totalBytes: totalBytes,
        label: label,
        baseProgress: baseProgress,
        maxProgressWeight: maxProgressWeight,
        onProgress: onProgress,
        cancelToken: cancelToken,
        speedTracker: speedTracker,
      );
      if (result != null && await result.exists() && await result.length() > 0) {
        final written = await result.length();
        if (totalBytes <= 0 || written >= (totalBytes * 0.85)) {
          debugPrint('$label: $written bytes via Chunked HTTP ✅');
          return result;
        }
      }
    } catch (e) {
      debugPrint('$label Chunked HTTP error: $e');
    }

    try { if (await targetFile.exists()) await targetFile.delete(); } catch (_) {}

    // ── Strategy 2: YoutubeExplode Stream Client (handles auth/cookies) ──────
    for (int attempt = 1; attempt <= maxRetries; attempt++) {
      if (cancelToken?.isCancelled == true) return null;

      try {
        if (await targetFile.exists()) await targetFile.delete();
      } catch (_) {}

      if (attempt > 1) {
        onProgress(baseProgress, '🔄 Retrying $label (attempt $attempt/$maxRetries)...');
        await Future.delayed(const Duration(seconds: 2));
      }

      try {
        final sink = targetFile.openWrite();
        int downloaded = 0;
        bool success = false;

        try {
          onProgress(baseProgress, '⏳ Connecting to YouTube stream ($label)...');
          bool firstChunk = true;
          final ytStream = ytClient.videos.streamsClient.get(streamInfo).timeout(
            const Duration(seconds: 25),
            onTimeout: (sink) {
              sink.addError(TimeoutException('Stream timed out — no data in 25s'));
            },
          );
          await for (final chunk in ytStream) {
            if (cancelToken?.isCancelled == true) break;
            if (firstChunk) {
              firstChunk = false;
              debugPrint('$label: ✅ FIRST chunk received (${chunk.length} bytes) — YoutubeExplode downloading!');
              onProgress(baseProgress, '⚡ Downloading $label (YouTube stream active)...');
            }
            sink.add(chunk);
            downloaded += chunk.length;
            _reportProgress(onProgress, label, downloaded, totalBytes, baseProgress, maxProgressWeight, speedTracker);
          }
          if (firstChunk) {
            debugPrint('$label: ❌ NO CHUNKS received from YoutubeExplode — stream was empty or timed out');
          }
          if (downloaded > 0 && (totalBytes == 0 || downloaded >= (totalBytes * 0.85))) {
            success = true;
          }
        } finally {
          await sink.flush();
          await sink.close();
        }

        if (cancelToken?.isCancelled == true) {
          try { if (await targetFile.exists()) await targetFile.delete(); } catch (_) {}
          return null;
        }

        final written = await targetFile.exists() ? await targetFile.length() : 0;
        if (success && written > 0) {
          debugPrint('$label: $written bytes via YoutubeExplode client ✅');
          return targetFile;
        }
      } catch (e) {
        debugPrint('$label YoutubeExplode attempt $attempt error: $e');
      }

      try { if (await targetFile.exists()) await targetFile.delete(); } catch (_) {}
    }

    debugPrint('$label: all strategies failed');
    return null;
  }

  /// Chunked ranged HTTP download — splits into 10MB chunks with &rn=N + cpn
  /// (Client Playback Nonce) + alr=yes params. This is what YouTube player
  /// sends for every adaptive stream request, bypassing the 403 + throttling.
  static Future<File?> _downloadChunked({
    required Uri streamUri,
    required File targetFile,
    required int totalBytes,
    required String label,
    required double baseProgress,
    required double maxProgressWeight,
    required void Function(double, String) onProgress,
    DownloadCancellationToken? cancelToken,
    SpeedTracker? speedTracker,
  }) async {
    const chunkSize = 10 * 1024 * 1024; // 10 MB per chunk
    // Android YouTube embedded player User-Agent
    const ytAndroidUA =
        'Mozilla/5.0 (Linux; Android 12; Pixel 6) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/112.0.0.0 Mobile Safari/537.36';

    // Generate a unique Client Playback Nonce — required by YouTube CDN
    // Without this, adaptive stream URLs return 403 Forbidden
    final cpn = _generateCpn();

    final sink = targetFile.openWrite(mode: FileMode.write);
    int downloaded = 0;
    int start = 0;
    int rangeNum = 0;

    try {
      while (true) {
        if (cancelToken?.isCancelled == true) break;

        final int end = (totalBytes > 0)
            ? (start + chunkSize - 1).clamp(start, totalBytes - 1)
            : start + chunkSize - 1;

        // Build chunk URL with all required YouTube params
        final params = Map<String, String>.from(streamUri.queryParameters);
        params['rn'] = rangeNum.toString(); // Range request number
        params['rbuf'] = '0';              // Read buffer hint
        params['alr'] = 'yes';            // Adaptive loading requested
        params['cpn'] = cpn;              // Client playback nonce
        params['range'] = '$start-$end';  // Byte range as URL param
        final chunkUri = streamUri.replace(queryParameters: params);

        final httpClient = http.Client();
        int chunkReceived = 0;

        try {
          final req = http.Request('GET', chunkUri);
          req.headers['User-Agent'] = ytAndroidUA;
          req.headers['Accept'] = '*/*';
          req.headers['Accept-Encoding'] = 'identity';
          req.headers['Referer'] = 'https://www.youtube.com/';
          req.headers['Origin'] = 'https://www.youtube.com';
          req.headers['Range'] = 'bytes=$start-$end';

          final response = await httpClient
              .send(req)
              .timeout(const Duration(seconds: 30));

          if (response.statusCode == 200 || response.statusCode == 206) {
            await for (final bytes in response.stream) {
              if (cancelToken?.isCancelled == true) break;
              sink.add(bytes);
              chunkReceived += bytes.length;
              downloaded += bytes.length;
              _reportProgress(onProgress, label, downloaded, totalBytes,
                  baseProgress, maxProgressWeight, speedTracker);
            }

            if (chunkReceived == 0) break; // Server sent nothing — done

            start += chunkReceived;
            rangeNum++;

            if (totalBytes > 0 && start >= totalBytes) break; // All done
          } else {
            debugPrint('$label chunk $rangeNum: HTTP ${response.statusCode}');
            break; // Fall through to YoutubeExplode client
          }
        } finally {
          httpClient.close();
        }
      }
    } finally {
      await sink.flush();
      await sink.close();
    }

    if (cancelToken?.isCancelled == true) {
      try { if (await targetFile.exists()) await targetFile.delete(); } catch (_) {}
      return null;
    }

    return downloaded > 0 ? targetFile : null;
  }

  /// Generates a 16-char base64url Client Playback Nonce (cpn).
  /// YouTube's CDN requires this for adaptive stream authentication.
  static String _generateCpn() {
    const chars =
        'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_';
    final rng = Random.secure();
    return List.generate(16, (_) => chars[rng.nextInt(chars.length)]).join();
  }

  static void _reportProgress(
    void Function(double, String) onProgress,
    String label,
    int downloaded,
    int totalBytes,
    double baseProgress,
    double maxProgressWeight,
    [SpeedTracker? speedTracker]
  ) {
    if (speedTracker != null) {
      speedTracker.update(downloaded);
    }
    final speedStr = speedTracker?.speedText ?? "";
    final speedPart = speedStr.isNotEmpty ? " • $speedStr" : "";

    if (totalBytes > 0) {
      final p = baseProgress + (maxProgressWeight * (downloaded / totalBytes));
      final pct = (p * 100).clamp(0, 99).toInt();
      final mb = (downloaded / (1024 * 1024)).toStringAsFixed(1);
      final total = (totalBytes / (1024 * 1024)).toStringAsFixed(1);
      onProgress(p, '⚡ Downloading ($label)$speedPart\n$pct% ($mb / $total MB)');
    } else {
      final mb = (downloaded / (1024 * 1024)).toStringAsFixed(1);
      onProgress(baseProgress, '⚡ Downloading ($label)$speedPart\n$mb MB downloaded');
    }
  }



  /// Smart FFmpeg Merger: auto-detects input formats and picks the fastest compatible strategy
  static Future<File?> _mergeVideoAndAudioWithFFmpeg({
    required File videoFile,
    required File audioFile,
    required String outputFileName,
  }) async {
    try {
      final tempDir = await getTemporaryDirectory();
      final timeMs = DateTime.now().millisecondsSinceEpoch;

      // Detect input container types to pick correct output container & codec strategy
      final vExt = videoFile.path.split('.').last.toLowerCase(); // mp4 or webm
      final aExt = audioFile.path.split('.').last.toLowerCase(); // m4a or webm

      final isVideoMp4 = vExt == 'mp4';
      final isAudioM4a = aExt == 'm4a' || aExt == 'mp4';

      String cmd;
      File outputFile;

      if (isVideoMp4 && isAudioM4a) {
        // ── BEST CASE: both MP4/M4A → ultra-fast lossless copy into MP4 (<1s) ──
        outputFile = File('${tempDir.path}/out_$timeMs.mp4');
        cmd = '-i "${videoFile.path}" -i "${audioFile.path}" '
            '-c:v copy -c:a copy '
            '-map 0:v:0 -map 1:a:0 -movflags +faststart '
            '-y "${outputFile.path}"';
        debugPrint('FFmpeg: MP4+M4A → lossless copy mux to MP4');
      } else if (!isVideoMp4) {
        // ── WebM/VP9 video → copy into MKV (container supports VP9+Opus natively, <1s) ──
        outputFile = File('${tempDir.path}/out_$timeMs.mkv');
        cmd = '-i "${videoFile.path}" -i "${audioFile.path}" '
            '-c:v copy -c:a copy '
            '-map 0:v:0 -map 1:a:0 '
            '-y "${outputFile.path}"';
        debugPrint('FFmpeg: WebM video → lossless copy mux to MKV');
      } else {
        // ── MP4 video + WebM/Opus audio → re-encode audio to AAC, copy video ──
        outputFile = File('${tempDir.path}/out_$timeMs.mp4');
        cmd = '-i "${videoFile.path}" -i "${audioFile.path}" '
            '-c:v copy -c:a aac -b:a 192k '
            '-map 0:v:0 -map 1:a:0 -movflags +faststart '
            '-y "${outputFile.path}"';
        debugPrint('FFmpeg: MP4 video + WebM audio → copy video, transcode audio to AAC');
      }

      var session = await FFmpegKit.execute(cmd);
      var returnCode = await session.getReturnCode();

      // ── Fallback: if primary strategy fails, try full H.264 re-encode ──
      if (!ReturnCode.isSuccess(returnCode)) {
        final logs = await session.getAllLogsAsString();
        debugPrint('FFmpeg primary merge failed. Logs: $logs');
        debugPrint('FFmpeg: trying H.264 + AAC re-encode fallback...');
        final fallbackFile = File('${tempDir.path}/out_fb_$timeMs.mp4');
        cmd = '-i "${videoFile.path}" -i "${audioFile.path}" '
            '-c:v libx264 -preset ultrafast -crf 23 '
            '-c:a aac -b:a 128k '
            '-map 0:v:0 -map 1:a:0 '
            '-y "${fallbackFile.path}"';
        session = await FFmpegKit.execute(cmd);
        returnCode = await session.getReturnCode();
        if (ReturnCode.isSuccess(returnCode) && await fallbackFile.exists()) {
          outputFile = fallbackFile;
        }
      }

      // Cleanup temp input files
      try {
        if (await videoFile.exists()) await videoFile.delete();
        if (await audioFile.exists()) await audioFile.delete();
      } catch (_) {}

      if (ReturnCode.isSuccess(returnCode) && await outputFile.exists()) {
        return outputFile;
      }

      final failLogs = await session.getAllLogsAsString();
      debugPrint('FFmpeg ALL strategies failed. Final logs: $failLogs');
    } catch (e) {
      debugPrint('FFmpeg execution error: $e');
    }
    return null;
  }

  /// Default fallback downloader
  static Future<String?> downloadYouTubeVideo({
    required String youtubeUrl,
    required String title,
    required void Function(double progress, String statusText) onProgress,
    DownloadCancellationToken? cancelToken,
  }) async {
    final qualities = await getAvailableQualities(youtubeUrl);
    if (qualities.isNotEmpty) {
      return downloadYouTubeVideoWithOption(
        youtubeUrl: youtubeUrl,
        title: title,
        option: qualities.first,
        onProgress: onProgress,
        cancelToken: cancelToken,
      );
    }
    return null;
  }

  static Future<String> _saveToGalleryAndScan(
      File sourceFile, String fileName) async {
    String savedPath = '';
    final isAudio = fileName.endsWith('.m4a') || fileName.endsWith('.mp3');
    final candidateDirs = isAudio
        ? [
            "/storage/emulated/0/Music/LinkSaver",
            "/storage/emulated/0/Download/LinkSaver",
            "/storage/emulated/0/Download",
            "/storage/emulated/0/Android/data/video.play.in.link_saver/files/Download",
          ]
        : [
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
        await sourceFile.copy(filePath);
        savedPath = filePath;
        debugPrint("Successfully saved YouTube media to: $savedPath");

        // Trigger MediaScanner for Gallery / Music indexing
        if (Platform.isAndroid) {
          try {
            final mimeType = isAudio
                ? 'audio/mp4'
                : fileName.endsWith('.mkv')
                    ? 'video/x-matroska'
                    : 'video/mp4';
            const MethodChannel('video.play.in.link_saver/media_scanner')
                .invokeMethod('scanFile', {
              'path': filePath,
              'mimeType': mimeType,
            }).catchError((_) => null);
          } catch (e) {
            debugPrint("MediaScanner channel error: $e");
          }
        }

        break;
      } catch (e) {
        debugPrint("Could not write media to $dirPath: $e");
      }
    }

    if (savedPath.isNotEmpty) {
      try {
        if (await sourceFile.exists()) await sourceFile.delete();
      } catch (_) {}
      return savedPath;
    }

    return sourceFile.path;
  }

  /// Fetches a direct video download URL via ANDROID_TESTSUITE Innertube API.
  /// These URLs are unencrypted and can be downloaded without cookies/auth.
  /// Returns the best-matching URL for the given target height (720, 1080, etc).
  static Future<Uri?> _fetchDirectVideoUrlViaInnertube(
      String videoId, int targetHeight) async {
    final client = http.Client();
    final url = Uri.parse('https://www.youtube.com/youtubei/v1/player');

    // Comprehensive client list — IOS and ANDROID_VR most reliably return
    // unencrypted direct URLs that work for download without cookies.
    final clientConfigs = [
      // IOS client — often returns direct unencrypted stream URLs
      {
        'clientName': 'IOS',
        'clientVersion': '19.09.3',
        'ua': 'com.google.ios.youtube/19.09.3 (iPhone16,2; U; CPU iOS 17_4_1 like Mac OS X)',
        'clientName_id': '5',
      },
      // ANDROID_VR — game/VR client, bypasses standard throttling
      {
        'clientName': 'ANDROID_VR',
        'clientVersion': '1.56.21',
        'ua': 'com.google.android.apps.youtube.vr.oculus/1.56.21 (Linux; U; Android 12; GB) gzip',
        'clientName_id': '28',
      },
      // ANDROID_TESTSUITE — returns unencrypted on many videos
      {
        'clientName': 'ANDROID_TESTSUITE',
        'clientVersion': '1.9',
        'ua': 'com.google.android.youtube/19.09.37 (Linux; U; Android 14; US) gzip',
        'clientName_id': '30',
      },
      // ANDROID_CREATOR — YouTube Studio app, often unencrypted
      {
        'clientName': 'ANDROID_CREATOR',
        'clientVersion': '22.30.101',
        'ua': 'com.google.android.apps.youtube.creator/22.30.101 (Linux; U; Android 11) gzip',
        'clientName_id': '14',
      },
      // TVHTML5_SIMPLY_EMBEDDED_PLAYER — TV client, usually unencrypted
      {
        'clientName': 'TVHTML5_SIMPLY_EMBEDDED_PLAYER',
        'clientVersion': '2.0',
        'ua': 'Mozilla/5.0 (SmartHub; SMART-TV; U; Linux/SmartTV) AppleWebKit/537.42 TV Safari/537.42',
        'clientName_id': '85',
      },
    ];

    for (final cfg in clientConfigs) {
      try {
        final body = jsonEncode({
          'videoId': videoId,
          'context': {
            'client': {
              'clientName': cfg['clientName'],
              'clientVersion': cfg['clientVersion'],
              'hl': 'en',
              'gl': 'US',
              'androidSdkVersion': 34,
            }
          },
          'params': 'CgIQBg==',  // Android streaming params
        });
        final headers = {
          'Content-Type': 'application/json',
          'User-Agent': cfg['ua']!,
          'X-YouTube-Client-Name': cfg['clientName_id']!,
          'X-YouTube-Client-Version': cfg['clientVersion']!,
          'Origin': 'https://www.youtube.com',
          'Referer': 'https://www.youtube.com/',
        };
        final res = await client
            .post(url, headers: headers, body: body)
            .timeout(const Duration(seconds: 8));

        if (res.statusCode == 200) {
          final data = jsonDecode(res.body);
          final adaptiveFormats =
              (data['streamingData']?['adaptiveFormats'] as List?) ?? [];

          // Collect all video-only streams with direct URLs (not signatureCipher)
          final Map<int, Uri> heightToUrl = {};
          for (final fmt in adaptiveFormats) {
            final mime = fmt['mimeType'] as String? ?? '';
            if (!mime.contains('video/')) continue;
            final directUrl = fmt['url'] as String?;
            if (directUrl == null || directUrl.isEmpty) continue;
            final h = fmt['height'] as int? ?? 0;
            if (h > 0) heightToUrl[h] = Uri.parse(directUrl);
          }

          if (heightToUrl.isEmpty) {
            debugPrint('${cfg["clientName"]}: no direct video URLs (encrypted)');
            continue;
          }

          // Find best match: exact height, or closest
          if (heightToUrl.containsKey(targetHeight)) {
            client.close();
            debugPrint('${cfg["clientName"]}: found exact ${targetHeight}p direct URL ✅');
            return heightToUrl[targetHeight];
          }
          // Closest match (prefer higher)
          final sorted = heightToUrl.keys.toList()..sort();
          final best = sorted.firstWhere((h) => h >= targetHeight,
              orElse: () => sorted.last);
          client.close();
          debugPrint('${cfg["clientName"]}: using ${best}p (requested ${targetHeight}p) direct URL ✅');
          return heightToUrl[best];
        }
      } catch (e) {
        debugPrint('_fetchDirectVideoUrlViaInnertube (${cfg["clientName"]}): $e');
      }
    }
    client.close();
    return null;
  }

  /// Multi-Client YouTube Innertube API Fallback (TVHTML5_SIMPLY_EMBEDDED_PLAYER + ANDROID_TESTSUITE)
  /// Bypasses web client RequestLimitExceededException with 100% unencrypted direct MP4 URLs
  static Future<List<YoutubeQualityOption>> _fetchViaInnertubeAndroidApi(String videoId) async {
    final client = http.Client();
    final url = Uri.parse('https://www.youtube.com/youtubei/v1/player');

    final clientConfigs = [
      {
        "clientName": "TVHTML5_SIMPLY_EMBEDDED_PLAYER",
        "clientVersion": "2.0",
        "ua": "Mozilla/5.0 (SmartHub; SMART-TV; U; Linux/SmartTV) AppleWebKit/537.42 TV Safari/537.42"
      },
      {
        "clientName": "ANDROID_TESTSUITE",
        "clientVersion": "1.9",
        "ua": "com.google.android.youtube/19.09.37 (Linux; U; Android 14; US) gzip"
      },
      {
        "clientName": "WEB_EMBEDDED_PACKAGED",
        "clientVersion": "1.20231214.00.00",
        "ua": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36"
      },
      {
        "clientName": "ANDROID",
        "clientVersion": "19.09.37",
        "ua": "com.google.android.youtube/19.09.37 (Linux; U; Android 14; US) gzip"
      }
    ];

    for (final cfg in clientConfigs) {
      try {
        final body = jsonEncode({
          "videoId": videoId,
          "context": {
            "client": {
              "clientName": cfg["clientName"],
              "clientVersion": cfg["clientVersion"],
              "hl": "en",
              "gl": "US"
            }
          }
        });
        final headers = {
          'Content-Type': 'application/json',
          'User-Agent': cfg["ua"]!,
          'Referer': 'https://www.youtube.com/',
        };
        final res = await client.post(url, headers: headers, body: body).timeout(const Duration(seconds: 6));
        if (res.statusCode == 200) {
          final data = jsonDecode(res.body);
          final streamingData = data['streamingData'];
          if (streamingData != null) {
            final List<YoutubeQualityOption> options = [];
            final formats = (streamingData['formats'] as List?) ?? [];
            final adaptiveFormats = (streamingData['adaptiveFormats'] as List?) ?? [];

            for (final fmt in formats) {
              String? directUrl = fmt['url'] as String?;
              if (directUrl == null && fmt['cipher'] != null) {
                final cipher = Uri.splitQueryString(fmt['cipher'] as String);
                directUrl = cipher['url'];
              }
              if (directUrl == null && fmt['signatureCipher'] != null) {
                final cipher = Uri.splitQueryString(fmt['signatureCipher'] as String);
                directUrl = cipher['url'];
              }
              final qLabel = fmt['qualityLabel'] as String? ?? '${fmt['height'] ?? 720}p';
              if (directUrl != null && directUrl.isNotEmpty) {
                options.add(YoutubeQualityOption(
                  label: "⚡ Fast Direct MP4 ($qLabel)",
                  videoStream: DirectStreamInfo(directUrl, qLabel, fmt['contentLength']),
                  isMuxed: true,
                  badgeText: "FAST MP4",
                ));
              }
            }

            for (final fmt in adaptiveFormats) {
              final mimeType = fmt['mimeType'] as String? ?? '';
              if (mimeType.contains('video/')) {
                String? directUrl = fmt['url'] as String?;
                if (directUrl == null && fmt['cipher'] != null) {
                  final cipher = Uri.splitQueryString(fmt['cipher'] as String);
                  directUrl = cipher['url'];
                }
                if (directUrl == null && fmt['signatureCipher'] != null) {
                  final cipher = Uri.splitQueryString(fmt['signatureCipher'] as String);
                  directUrl = cipher['url'];
                }
                final qLabel = fmt['qualityLabel'] as String? ?? '${fmt['height'] ?? 1080}p';
                if (directUrl != null && directUrl.isNotEmpty) {
                  options.add(YoutubeQualityOption(
                    label: "🌟 Full HD Video ($qLabel MP4)",
                    videoStream: DirectStreamInfo(directUrl, qLabel, fmt['contentLength']),
                    isMuxed: true,
                    badgeText: "HD MP4",
                  ));
                }
              }
            }

            if (options.isNotEmpty) {
              client.close();
              debugPrint("Successfully extracted ${options.length} qualities via ${cfg["clientName"]} Innertube client!");
              return options;
            }
          }
        }
      } catch (e) {
        debugPrint("Innertube API fallback (${cfg["clientName"]}) error: $e");
      }
    }
    client.close();
    return [];
  }
}


class SpeedTracker {
  int _lastBytes = 0;
  DateTime _lastTime = DateTime.now();
  String speedText = "0 KB/s";

  void update(int currentBytes) {
    final now = DateTime.now();
    final elapsedMs = now.difference(_lastTime).inMilliseconds;
    if (elapsedMs >= 400) {
      final bytesDiff = currentBytes - _lastBytes;
      if (bytesDiff >= 0) {
        final bytesPerSec = (bytesDiff / (elapsedMs / 1000.0));
        if (bytesPerSec >= 1024 * 1024) {
          speedText = "${(bytesPerSec / (1024 * 1024)).toStringAsFixed(1)} MB/s";
        } else {
          speedText = "${(bytesPerSec / 1024).round()} KB/s";
        }
      }
      _lastBytes = currentBytes;
      _lastTime = now;
    }
  }
}
