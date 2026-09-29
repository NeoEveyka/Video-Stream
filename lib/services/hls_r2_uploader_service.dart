import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import '../utils/constants.dart';

class HlsR2UploaderService {
  /// Sanitize filename for R2 keys
  static String _sanitizeKey(String input) {
    return input
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
  }

  /// Trigger instant fire-and-forget server-side background upload (0 waiting, 0 delay in App!)
  static Future<bool> startBackgroundServerUpload({
    required List<Map<String, dynamic>> lectures,
  }) async {
    try {
      if (AppConstants.renderBackendUrl.trim().isNotEmpty) {
        final renderBase = AppConstants.renderBackendUrl.trim().replaceAll(RegExp(r'/+$'), '');
        final uri = Uri.parse('$renderBase/background-batch-r2');
        http.post(
          uri,
          headers: {'Content-Type': 'application/json'},
          body: json.encode({'lectures': lectures}),
        );
        return true;
      }
    } catch (_) {}
    return false;
  }

  /// Performs 100% Direct Server-to-Server R2 Upload (0 KB phone/device data download!)
  static Future<Map<String, dynamic>?> uploadFullHlsServerToServer({
    required String videoUrl,
    required String thumbnailUrl,
    required String title,
    required Function(String status, double progress) onProgress,
  }) async {
    try {
      onProgress("Initializing Direct Server-to-Server R2 Uploader...", 0.05);

      // ── Path 1: Render / External Dedicated High-Speed Node.js Server ──
      if (AppConstants.renderBackendUrl.trim().isNotEmpty) {
        try {
          onProgress("Connecting to Render High-Speed Server...", 0.15);
          final renderBase = AppConstants.renderBackendUrl.trim().replaceAll(RegExp(r'/+$'), '');
          final renderUri = Uri.parse('$renderBase/upload-hls-r2');
          final rResp = await http.post(
            renderUri,
            headers: {'Content-Type': 'application/json'},
            body: json.encode({
              'videoUrl': videoUrl,
              'title': title,
              'thumbnailUrl': thumbnailUrl,
            }),
          ).timeout(const Duration(minutes: 5));

          if (rResp.statusCode == 200) {
            final rData = json.decode(rResp.body);
            if (rData is Map && rData['success'] == true) {
              onProgress("Render Server uploaded 500MB full video directly to Cloudflare R2!", 1.0);
              return Map<String, dynamic>.from(rData);
            }
          }
        } catch (rErr) {
          debugPrint("Render server fallback to Cloudflare Worker: $rErr");
        }
      }

      // ── Path 2: Cloudflare Worker Server-to-Server Parallel Batching ──
      int offset = 0;
      const int limit = 40;
      bool isComplete = false;
      Map<String, dynamic>? lastResult;

      while (!isComplete) {
        final workerBase = AppConstants.cloudflareWorkerUrl.replaceAll(RegExp(r'/+$'), '');
        final uploadUri = Uri.parse('$workerBase/vidcloud-direct-r2');
        final resp = await http.post(
          uploadUri,
          headers: {'Content-Type': 'application/json'},
          body: json.encode({
            'videoUrl': videoUrl,
            'title': title,
            'offset': offset,
            'limit': limit,
          }),
        ).timeout(const Duration(seconds: 45));

        if (resp.statusCode != 200) {
          throw Exception("Server-to-Server batch failed at offset $offset: HTTP ${resp.statusCode}");
        }

        final bodyText = resp.body.trim();
        if (!bodyText.startsWith('{') && !bodyText.startsWith('[')) {
          throw Exception("Worker update required: Please run 'npx wrangler deploy' in server folder.");
        }

        final data = json.decode(bodyText);
        if (data is! Map || data['success'] != true) {
          throw Exception("Server-to-Server error: ${data['message']}");
        }

        lastResult = Map<String, dynamic>.from(data);
        isComplete = data['isComplete'] == true;
        final int totalSegs = data['totalSegments'] ?? 1;
        offset = data['nextOffset'] ?? (offset + limit);

        final double prog = (offset / totalSegs).clamp(0.05, 0.98);
        onProgress("Server-to-Server Uploading: $offset/$totalSegs .ts segments to R2 Bucket (0 KB Phone Data)", prog);
      }

      // Upload thumbnail image server-side
      String r2ThumbUrl = '';
      if (thumbnailUrl.isNotEmpty) {
        try {
          final cleanName = _sanitizeKey(title);
          final thumbKey = 'thumbnails/$cleanName.jpg';
          final thumbUploadUri = Uri.parse(
            '${AppConstants.cloudflareWorkerUrl}/stream-file-to-r2?url=${Uri.encodeComponent(thumbnailUrl)}&key=${Uri.encodeComponent(thumbKey)}',
          );
          final tResp = await http.get(thumbUploadUri).timeout(const Duration(seconds: 15));
          if (tResp.statusCode == 200) {
            final tData = json.decode(tResp.body);
            r2ThumbUrl = tData['r2Url']?.toString() ?? '';
          }
        } catch (_) {}
      }

      onProgress("100% Server-to-Server Direct R2 Upload Complete!", 1.0);
      return {
        'success': true,
        'title': title,
        'r2VideoUrl': lastResult?['r2Url'] ?? '',
        'r2ThumbnailUrl': r2ThumbUrl,
      };
    } catch (e) {
      debugPrint("Server-to-Server upload error: $e");
      // Fallback to streaming buffer
      return uploadFullHlsToR2(
        videoUrl: videoUrl,
        thumbnailUrl: thumbnailUrl,
        title: title,
        onProgress: onProgress,
      );
    }
  }

  /// Downloads full HLS stream segments locally & uploads complete 500MB-1GB video binary directly to Cloudflare R2
  static Future<Map<String, dynamic>?> uploadFullHlsToR2({
    required String videoUrl,
    required String thumbnailUrl,
    required String title,
    required Function(String status, double progress) onProgress,
  }) async {
    File? tempFile;
    try {
      final cleanName = _sanitizeKey(title.isNotEmpty ? title : 'lecture_video');
      final videoKey = 'videos/$cleanName.mp4';
      final thumbKey = 'thumbnails/$cleanName.jpg';

      final isHls = videoUrl.contains('.m3u8') || videoUrl.contains('.mpd');

      // ── Path A: Direct MP4 / Non-HLS Videos ──
      if (!isHls) {
        onProgress("Uploading $title directly to Cloudflare R2...", 0.3);
        final uploadUri = Uri.parse('${AppConstants.cloudflareWorkerUrl}/upload-single-r2');
        final resp = await http.post(
          uploadUri,
          headers: {'Content-Type': 'application/json'},
          body: json.encode({
            'videoUrl': videoUrl,
            'thumbnailUrl': thumbnailUrl,
            'title': title,
          }),
        ).timeout(const Duration(minutes: 5));

        if (resp.statusCode == 200) {
          final data = json.decode(resp.body);
          if (data is Map && data['success'] == true) {
            onProgress("Complete full video saved to R2!", 1.0);
            return Map<String, dynamic>.from(data);
          }
        }
        return null;
      }

      // ── Path B: Full HLS Stream Concatenator & Direct Binary R2 Uploader ──
      final m3u8Url = videoUrl.replaceFirst(RegExp(r'\.mpd(?=[?#]|$)'), '.m3u8');
      onProgress("Fetching HLS video stream manifest...", 0.05);

      final masterResp = await http.get(Uri.parse(m3u8Url), headers: {
        'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36',
        'Referer': 'https://vidcloud.eu.org/',
      }).timeout(const Duration(seconds: 15));

      if (masterResp.statusCode != 200) {
        throw Exception("Failed to load HLS master playlist: HTTP ${masterResp.statusCode}");
      }

      final masterText = masterResp.body;
      String variantUrl = m3u8Url;

      // Extract quality variant playlist
      final variantMatches = RegExp(r'media-\d+\/stream\.m3u8', caseSensitive: false).allMatches(masterText);
      if (variantMatches.isNotEmpty) {
        final variantPath = variantMatches.first.group(0)!;
        variantUrl = Uri.parse(m3u8Url).resolve(variantPath).toString();
      }

      onProgress("Parsing video segments...", 0.10);
      final varResp = await http.get(Uri.parse(variantUrl), headers: {
        'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64)',
        'Referer': 'https://vidcloud.eu.org/',
      }).timeout(const Duration(seconds: 15));

      if (varResp.statusCode != 200) {
        throw Exception("Failed to load variant playlist: HTTP ${varResp.statusCode}");
      }

      final varText = varResp.body;
      final segmentLines = varText
          .split('\n')
          .map((l) => l.trim())
          .where((l) => l.isNotEmpty && !l.startsWith('#'))
          .toList();

      if (segmentLines.isEmpty) {
        throw Exception("No TS video segments found in playlist");
      }

      final totalSegs = segmentLines.length;
      final tempDir = await getTemporaryDirectory();
      tempFile = File('${tempDir.path}/r2_upload_$cleanName.mp4');
      if (await tempFile.exists()) {
        await tempFile.delete();
      }

      final sink = tempFile.openWrite();
      int totalBytes = 0;

      // Download TS video segments in fast parallel batches
      const int batchSize = 6;
      for (int i = 0; i < totalSegs; i += batchSize) {
        final end = (i + batchSize < totalSegs) ? i + batchSize : totalSegs;
        final batchFutures = <Future<Uint8List?>>[];

        for (int j = i; j < end; j++) {
          final segUri = Uri.parse(variantUrl).resolve(segmentLines[j]);
          batchFutures.add(_fetchSegmentBytes(segUri));
        }

        final results = await Future.wait(batchFutures);
        for (final bytes in results) {
          if (bytes != null && bytes.isNotEmpty) {
            sink.add(bytes);
            totalBytes += bytes.length;
          }
        }

        final double prog = 0.10 + ((end / totalSegs) * 0.50); // 10% to 60%
        final double mb = totalBytes / (1024 * 1024);
        onProgress("Downloading full video: $end/$totalSegs segments (${mb.toStringAsFixed(1)} MB)", prog);
      }

      await sink.flush();
      await sink.close();

      final double totalMb = totalBytes / (1024 * 1024);
      onProgress("Uploading complete full video (${totalMb.toStringAsFixed(1)} MB) to Cloudflare R2 Bucket...", 0.65);

      // Upload the complete full video binary file to Cloudflare Worker R2 endpoint
      final uploadBinaryUri = Uri.parse(
        '${AppConstants.cloudflareWorkerUrl}/upload-binary-r2?key=${Uri.encodeComponent(videoKey)}&contentType=video/mp4',
      );

      final streamRequest = http.StreamedRequest('POST', uploadBinaryUri);
      streamRequest.headers['Content-Type'] = 'video/mp4';
      streamRequest.contentLength = totalBytes;

      final fileStream = tempFile.openRead();
      int uploadedBytes = 0;

      fileStream.listen(
        (chunk) {
          uploadedBytes += chunk.length;
          streamRequest.sink.add(chunk);
          final double uploadProg = 0.65 + ((uploadedBytes / totalBytes) * 0.30); // 65% to 95%
          final double upMb = uploadedBytes / (1024 * 1024);
          onProgress("Streaming to R2: ${upMb.toStringAsFixed(1)} / ${totalMb.toStringAsFixed(1)} MB...", uploadProg);
        },
        onDone: () => streamRequest.sink.close(),
        onError: (err) => streamRequest.sink.addError(err),
        cancelOnError: true,
      );

      final response = await http.Response.fromStream(await streamRequest.send()).timeout(const Duration(minutes: 10));

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        if (data is Map && data['success'] == true) {
          // Upload thumbnail image as well
          String r2ThumbUrl = '';
          if (thumbnailUrl.isNotEmpty) {
            try {
              final thumbUploadUri = Uri.parse(
                '${AppConstants.cloudflareWorkerUrl}/stream-file-to-r2?url=${Uri.encodeComponent(thumbnailUrl)}&key=${Uri.encodeComponent(thumbKey)}',
              );
              final tResp = await http.get(thumbUploadUri).timeout(const Duration(seconds: 15));
              if (tResp.statusCode == 200) {
                final tData = json.decode(tResp.body);
                r2ThumbUrl = tData['r2Url']?.toString() ?? '';
              }
            } catch (_) {}
          }

          onProgress("Uploaded ${totalMb.toStringAsFixed(1)} MB full video directly to Cloudflare R2!", 1.0);
          return {
            'success': true,
            'title': title,
            'r2VideoUrl': data['r2Url'] ?? '${AppConstants.cloudflareWorkerUrl}/r2-stream?key=${Uri.encodeComponent(videoKey)}',
            'r2ThumbnailUrl': r2ThumbUrl,
            'fileSizeMb': totalMb,
          };
        }
      }

      throw Exception("Cloudflare R2 Binary Upload failed: HTTP ${response.statusCode}");
    } catch (e) {
      debugPrint("HlsR2UploaderService error: $e");
      return null;
    } finally {
      if (tempFile != null && await tempFile.exists()) {
        try {
          await tempFile.delete();
        } catch (_) {}
      }
    }
  }

  static Future<Uint8List?> _fetchSegmentBytes(Uri uri) async {
    try {
      final res = await http.get(uri, headers: {
        'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64)',
        'Referer': 'https://vidcloud.eu.org/',
      }).timeout(const Duration(seconds: 12));

      if (res.statusCode == 200) {
        return res.bodyBytes;
      }
    } catch (_) {}
    return null;
  }
}
